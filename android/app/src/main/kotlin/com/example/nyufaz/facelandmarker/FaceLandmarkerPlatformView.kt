package com.example.nyufaz.facelandmarker

import android.content.Context
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RectF
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.view.Surface
import android.view.Gravity
import android.view.View
import android.widget.FrameLayout
import androidx.camera.core.CameraSelector
import androidx.camera.camera2.interop.Camera2CameraInfo
import androidx.camera.core.CameraFilter
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import androidx.lifecycle.ProcessLifecycleOwner
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.EventChannel.EventSink
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.platform.PlatformView
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicReference

// ─────────────────────────────────────────────────────────────────────────────
// REQUIRED in android/app/build.gradle:
//   implementation "androidx.lifecycle:lifecycle-process:2.7.0"
// ─────────────────────────────────────────────────────────────────────────────

/**
 * Android native camera + MediaPipe FaceLandmarker.
 *
 * Key improvements vs. original:
 *  - BLACK SCREEN FIX: Uses ProcessLifecycleOwner (always available) instead of
 *    walking the context chain (which returns null in PlatformView contexts).
 *  - RACE FIX: Camera starts only after both the EventChannel listener is attached
 *    AND the PreviewView is attached to its window.
 *  - INSTANT CAPTURE: Stores a display-ready (rotated + mirrored) bitmap from
 *    every analysis frame. Capture reads that buffer directly — zero shutter delay.
 *  - NO GC FREEZE: Every intermediate Bitmap is recycled immediately after use.
 *  - CRASH FIX (cropToFace): Guards against zero/negative crop dimensions.
 *  - onEmpty sends null so Dart receives a proper "no face" signal.
 */
class FaceLandmarkerPlatformView(
    private val context: Context,
    messenger: BinaryMessenger,
) : PlatformView, LandmarkerListener {

    private val tag = "FaceLandmarkerPV"
    private val mainHandler = Handler(Looper.getMainLooper())

    // ── Views ─────────────────────────────────────────────────────────────────

    private val root = FrameLayout(context).apply {
        layoutParams = FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.MATCH_PARENT,
        )
    }

    private val previewView = PreviewView(context).apply {
        layoutParams = FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.MATCH_PARENT,
        ).also { it.gravity = Gravity.CENTER }
        implementationMode = PreviewView.ImplementationMode.COMPATIBLE
        scaleType = PreviewView.ScaleType.FILL_CENTER
        setBackgroundColor(Color.BLACK)
    }

    private val guideOverlay = GuideOverlayView(context).apply {
        layoutParams = FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.MATCH_PARENT,
        )
        setLayerType(View.LAYER_TYPE_SOFTWARE, null)
    }

    // ── Channels ──────────────────────────────────────────────────────────────

    private val eventChannel = EventChannel(messenger, "face_landmarker_camera/events")
    private val methodChannel = MethodChannel(messenger, "face_landmarker_camera/methods")
    private var eventSink: EventSink? = null

    // ── Executors ─────────────────────────────────────────────────────────────

    /** Single-threaded: serialises all frame bitmap mutations safely. */
    private val analysisExecutor = Executors.newSingleThreadExecutor()

    /** Separate thread for compress/encode so analysisExecutor stays unblocked. */
    private val captureExecutor = Executors.newSingleThreadExecutor()

    // ── Landmark state ────────────────────────────────────────────────────────

    @Volatile private var lastFrame: LandmarkerFrame? = null
    private var lastSentAtMs = 0L
    private var cameraBound = false
    private var isStartingCamera = false
    private var startRetryCount = 0

    /** Camera2 id; written on main, read when building event payloads from the landmarker thread. */
    @Volatile
    private var selectedCameraId: String? = null

    /** User calibration 0/90/180/270; combined with sensor rotation for pipeline + debug. */
    @Volatile
    private var rotationOffsetDegrees: Int = 0

    @Volatile
    private var lastRotationDegrees: Int = 0

    /** True when selected camera is front-facing; controls horizontal mirror in capture + MediaPipe. */
    @Volatile
    private var mirrorForFrontCamera: Boolean = true

    private var cameraProvider: ProcessCameraProvider? = null

    // ── Instant-capture frame buffer ──────────────────────────────────────────
    // Holds the latest display-ready (rotated + mirrored) bitmap produced by the
    // analysis executor. AtomicReference gives lock-free reads from captureExecutor.
    // Writes only happen on analysisExecutor (single thread), so there is no
    // concurrent write conflict.

    private data class CaptureFrame(val bitmap: Bitmap)

    private val captureFrameRef = AtomicReference<CaptureFrame?>(null)
    private val maxStartRetries = 5

    // ── MediaPipe ─────────────────────────────────────────────────────────────

    private val landmarkerHelper = FaceLandmarkerHelper(context = context, listener = this)

    // ─────────────────────────────────────────────────────────────────────────
    // Init
    // ─────────────────────────────────────────────────────────────────────────

    init {
        root.addView(previewView)
        root.addView(guideOverlay)
        setupChannels()
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Channel setup
    // ─────────────────────────────────────────────────────────────────────────

    private fun setupChannels() {
        eventChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventSink?) {
                eventSink = events
                startIfReady()
            }
            override fun onCancel(arguments: Any?) {
                eventSink = null
            }
        })

        methodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "capture" -> handleInstantCapture(result)
                "updateGuide" -> handleUpdateGuide(call, result)
                "getCameras" -> handleGetCameras(result)
                "selectCamera" -> handleSelectCamera(call, result)
                "setRotationOffsetDegrees" -> handleSetRotationOffset(call, result)
                "dispose" -> {
                    dispose()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        // FIX (race): only start once the view is ACTUALLY attached to the window.
        // This prevents the EventChannel from triggering a camera bind before the
        // PreviewView has a surface — which silently produces a black screen.
        previewView.addOnAttachStateChangeListener(object : View.OnAttachStateChangeListener {
            override fun onViewAttachedToWindow(v: View) {
                startIfReady()
            }
            override fun onViewDetachedFromWindow(v: View) {}
        })
    }

    /** Starts camera only when BOTH conditions are met. */
    private fun startIfReady() {
        if (
            !cameraBound &&
            !isStartingCamera &&
            previewView.isAttachedToWindow &&
            eventSink != null
        ) {
            startCameraAndLandmarker()
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Camera
    // ─────────────────────────────────────────────────────────────────────────

    private fun startCameraAndLandmarker() {
        isStartingCamera = true
        // Make start idempotent across retries.
        try {
            landmarkerHelper.start()
        } catch (e: Exception) {
            Log.e(tag, "Landmarker start failed: ${e.message}")
        }

        // FIX (black screen): ProcessLifecycleOwner is always available from
        // androidx.lifecycle:lifecycle-process and does NOT require context walking.
        val lifecycleOwner = ProcessLifecycleOwner.get()

        val cameraProviderFuture = ProcessCameraProvider.getInstance(context)
        cameraProviderFuture.addListener({
            try {
                val cameraProvider = cameraProviderFuture.get()
                this.cameraProvider = cameraProvider

                val displayRotation = previewView.display?.rotation ?: Surface.ROTATION_0
                val preview = Preview.Builder()
                    .setTargetRotation(displayRotation)
                    .build()
                    .also { it.setSurfaceProvider(previewView.surfaceProvider) }

                val analysis = ImageAnalysis.Builder()
                    .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                    .setOutputImageFormat(ImageAnalysis.OUTPUT_IMAGE_FORMAT_RGBA_8888)
                    .setTargetResolution(android.util.Size(640, 480))
                    .setTargetRotation(displayRotation)
                    .build()

                analysis.setAnalyzer(analysisExecutor) { imageProxy ->
                    try {
                        processAnalysisFrame(imageProxy)
                    } catch (e: Exception) {
                        Log.e(tag, "Analyzer error: ${e.message}")
                    } finally {
                        imageProxy.close()
                    }
                }

                val selector = buildCameraSelector(selectedCameraId)

                cameraProvider.unbindAll()
                cameraProvider.bindToLifecycle(lifecycleOwner, selector, preview, analysis)
                cameraBound = true
                isStartingCamera = false
                startRetryCount = 0
                Log.d(tag, "Camera bind succeeded")
            } catch (e: Exception) {
                isStartingCamera = false
                cameraBound = false
                Log.e(tag, "Camera bind failed: ${e.message}")
                scheduleCameraRetry()
            }

        }, ContextCompat.getMainExecutor(context))
    }

    private fun scheduleCameraRetry() {
        if (startRetryCount >= maxStartRetries) {
            Log.e(tag, "Camera start retries exhausted")
            return
        }
        if (!previewView.isAttachedToWindow || eventSink == null) {
            return
        }
        startRetryCount += 1
        val delayMs = (150L * startRetryCount).coerceAtMost(1000L)
        mainHandler.postDelayed({ startIfReady() }, delayMs)
    }

    /**
     * Runs on [analysisExecutor] for every camera frame.
     *
     * 1. Decodes RGBA bytes → Bitmap.
     * 2. Applies rotation + horizontal mirror (front camera) so the bitmap
     *    is in the same coordinate space as the MediaPipe landmark output.
     * 3. Swaps the new bitmap into [captureFrameRef], recycling the old one.
     * 4. Passes the original [ImageProxy] to MediaPipe (it handles orientation).
     */
    private fun processAnalysisFrame(imageProxy: ImageProxy) {
        // 1) Always run MediaPipe first.
        // Capture bitmap conversion can be device-fragile; recognition should not stop
        // because capture fails.
        try {
            landmarkerHelper.rotationOffsetDegrees = rotationOffsetDegrees
            landmarkerHelper.detectLiveStream(
                imageProxy,
                isFrontCamera = mirrorForFrontCamera,
            )
        } catch (e: Exception) {
            Log.e(tag, "Live detection failed: ${e.message}")
        }

        // 2) Best-effort capture preview bitmap for instant capture.
        try {
            val raw = imageProxyToBitmap(imageProxy)
            val rotDeg = imageProxy.imageInfo.rotationDegrees
            lastRotationDegrees = rotDeg
            val appliedRot = ((rotDeg + rotationOffsetDegrees) % 360 + 360) % 360

            // Rotate + mirror to match preview (front = mirrored).
            val displayBmp = toDisplayBitmap(
                src = raw,
                rotationDeg = appliedRot,
                mirrorH = mirrorForFrontCamera,
            )
            raw.recycle()

            // Swap into capture buffer; recycle the previous frame.
            captureFrameRef.getAndSet(CaptureFrame(displayBmp))?.bitmap?.recycle()
        } catch (e: Exception) {
            Log.e(tag, "Capture bitmap conversion failed: ${e.message}")
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Instant capture
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * Zero-shutter-delay capture.
     *
     * Reads the pre-built display bitmap from [captureFrameRef], makes a copy
     * (so the buffer can keep updating), crops to the face bbox, and JPEG-encodes —
     * all on [captureExecutor] to keep the main thread free.
     */
    private fun handleInstantCapture(result: MethodChannel.Result) {
        val last = lastFrame ?: run {
            result.error("NO_LANDMARKS", "No face landmarks available yet.", null)
            return
        }

        val frame = captureFrameRef.get() ?: run {
            result.error("NO_FRAME", "No camera frame buffered yet.", null)
            return
        }

        // Copy so the live buffer can keep being updated while we encode.
        val bitmapCopy = frame.bitmap.copy(Bitmap.Config.ARGB_8888, false)

        captureExecutor.execute {
            try {
                val cropped = cropToFace(bitmapCopy, last.bbox)
                val croppedW = cropped.width
                val croppedH = cropped.height

                val stream = ByteArrayOutputStream()
                cropped.compress(Bitmap.CompressFormat.JPEG, 90, stream)

                // FIX (GC freeze): recycle all intermediate bitmaps immediately.
                if (cropped !== bitmapCopy) bitmapCopy.recycle()
                cropped.recycle()

                val bytes = stream.toByteArray()
                mainHandler.post {
                    result.success(
                        mapOf(
                            "jpegBytes"   to bytes,
                            "bbox"        to last.bbox,
                            "imageWidth"  to croppedW,
                            "imageHeight" to croppedH,
                        )
                    )
                }
            } catch (e: Exception) {
                bitmapCopy.recycle()
                mainHandler.post {
                    result.error("CAPTURE_FAILED", e.message ?: "Unknown error", null)
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Guide overlay
    // ─────────────────────────────────────────────────────────────────────────

    private fun handleUpdateGuide(call: MethodCall, result: MethodChannel.Result) {
        val args = call.arguments as? Map<*, *>
        val guideSidePx = (args?.get("guideSidePx") as? Number)?.toFloat() ?: 0f
        val statusColor = args?.get("statusColor") as? String ?: "red"
        runOnMain { guideOverlay.updateGuide(guideSidePx, statusColor) }
        result.success(null)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // LandmarkerListener
    // ─────────────────────────────────────────────────────────────────────────

    override fun onError(error: String) {
        Log.e(tag, "FaceLandmarker error: $error")
    }

    override fun onResult(frame: LandmarkerFrame) {
        lastFrame = frame
        val sink = eventSink ?: return
        val now = SystemClock.uptimeMillis()
        if (now - lastSentAtMs < 66) return   // throttle to ~15 fps
        lastSentAtMs = now

        val appliedRot =
            ((lastRotationDegrees + rotationOffsetDegrees) % 360 + 360) % 360
        val payload = mapOf(
            "cameraId" to (selectedCameraId ?: ""),
            "bbox" to frame.bbox,
            "nose" to frame.nose?.toList(),
            "leftEye" to frame.leftEye?.toList(),
            "rightEye" to frame.rightEye?.toList(),
            "forehead" to frame.forehead?.toList(),
            "chin" to frame.chin?.toList(),
            "leftCheek" to frame.leftCheek?.toList(),
            "rightCheek" to frame.rightCheek?.toList(),
            "imageWidth" to frame.imageWidth,
            "imageHeight" to frame.imageHeight,
            "rotationDegrees" to lastRotationDegrees,
            "appliedRotationDegrees" to appliedRot,
        )
        runOnMain { sink.success(payload) }
    }

    override fun onEmpty() {
        // FIX: send null (not a map with only "detected:false") so Dart's
        // framesNullable() stream correctly yields null → "no face" branch.
        val sink = eventSink ?: return
        runOnMain { sink.success(null) }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Bitmap helpers
    // ─────────────────────────────────────────────────────────────────────────

    /**
     * Converts an RGBA_8888 [ImageProxy] plane to a Bitmap.
     * Accounts for row padding that some camera HALs add.
     */
    private fun imageProxyToBitmap(image: ImageProxy): Bitmap {
        val plane = image.planes[0]
        val buffer = plane.buffer
        val pixelStride = plane.pixelStride
        val rowStride = plane.rowStride
        val rowPadding = rowStride - pixelStride * image.width

        // Some devices deliver a ByteBuffer whose position is not 0.
        // copyPixelsFromBuffer reads from the current position, so always rewind.
        buffer.rewind()

        // Ensure the bitmap size matches the backing buffer capacity.
        // Expected bytes per row is rowStride (may include padding).
        val height = image.height
        val expectedBytes = rowStride * height
        if (buffer.remaining() < expectedBytes) {
            // Fallback: allocate tightly packed bitmap (no padding). This avoids
            // crashes on devices that report a rowStride larger than the buffer.
            val raw = Bitmap.createBitmap(image.width, height, Bitmap.Config.ARGB_8888)
            raw.copyPixelsFromBuffer(buffer)
            return raw
        }

        val paddedWidth = image.width + rowPadding / pixelStride
        val raw = Bitmap.createBitmap(paddedWidth, height, Bitmap.Config.ARGB_8888)
        raw.copyPixelsFromBuffer(buffer)

        return if (rowPadding == 0) {
            raw
        } else {
            val cropped = Bitmap.createBitmap(raw, 0, 0, image.width, image.height)
            raw.recycle()
            cropped
        }
    }

    /**
     * Returns a new Bitmap with [rotationDeg] applied and, optionally, a
     * horizontal mirror — producing a frame in display (selfie-view) orientation.
     *
     * The input [src] is NOT recycled here; the caller is responsible.
     */
    private fun toDisplayBitmap(src: Bitmap, rotationDeg: Int, mirrorH: Boolean): Bitmap {
        val matrix = Matrix()
        if (rotationDeg != 0) {
            matrix.postRotate(rotationDeg.toFloat())
        }
        if (mirrorH) {
            // After rotation, compute the width of the result to find the mirror axis.
            val resultW = if (rotationDeg % 180 != 0) src.height.toFloat()
                          else src.width.toFloat()
            matrix.postScale(-1f, 1f, resultW / 2f, 0f)
        }
        return if (matrix.isIdentity) {
            src.copy(src.config ?: Bitmap.Config.ARGB_8888, false)
        } else {
            Bitmap.createBitmap(src, 0, 0, src.width, src.height, matrix, true)
        }
    }

    /**
     * Crops [bitmap] to the bounding box described by normalised [bbox] coords
     * [left, top, right, bottom], padded by 25 % to include the full head.
     *
     * FIX: guards against zero / negative dimensions (original could crash with
     * IllegalArgumentException when the bbox touched the image edge).
     */
    private fun cropToFace(bitmap: Bitmap, bbox: List<Float>): Bitmap {
        val imgW = bitmap.width
        val imgH = bitmap.height

        val left   = (bbox[0] * imgW).toInt().coerceIn(0, imgW - 1)
        val top    = (bbox[1] * imgH).toInt().coerceIn(0, imgH - 1)
        val right  = (bbox[2] * imgW).toInt().coerceIn(0, imgW)
        val bottom = (bbox[3] * imgH).toInt().coerceIn(0, imgH)

        val faceW  = (right - left).coerceAtLeast(1)
        val faceH  = (bottom - top).coerceAtLeast(1)
        val padded = (maxOf(faceW, faceH) * 1.25f).toInt().coerceAtLeast(1)

        val cx = left + faceW / 2
        val cy = top  + faceH / 2

        val cropX = (cx - padded / 2).coerceIn(0, imgW - 1)
        val cropY = (cy - padded / 2).coerceIn(0, imgH - 1)

        val maxW = (imgW - cropX).coerceAtLeast(1)
        val maxH = (imgH - cropY).coerceAtLeast(1)
        val finalSize = minOf(padded, maxW, maxH).coerceAtLeast(1)

        return Bitmap.createBitmap(bitmap, cropX, cropY, finalSize, finalSize)
    }

    private fun handleGetCameras(result: MethodChannel.Result) {
        try {
            val cm = context.getSystemService(Context.CAMERA_SERVICE) as CameraManager
            val ids = cm.cameraIdList.toList()
            val list = ids.map { id ->
                val chars = cm.getCameraCharacteristics(id)
                val facing = chars.get(CameraCharacteristics.LENS_FACING)
                val facingStr = when (facing) {
                    CameraCharacteristics.LENS_FACING_FRONT -> "front"
                    CameraCharacteristics.LENS_FACING_BACK -> "back"
                    CameraCharacteristics.LENS_FACING_EXTERNAL -> "external"
                    else -> "unknown"
                }
                mapOf(
                    "cameraId" to id,
                    "lensFacing" to facingStr,
                    "label" to "Camera $id ($facingStr)",
                )
            }
            result.success(list)
        } catch (e: Exception) {
            result.error("GET_CAMERAS_FAILED", e.message ?: "Unknown error", null)
        }
    }

    private fun handleSelectCamera(call: MethodCall, result: MethodChannel.Result) {
        val args = call.arguments as? Map<*, *>
        val cameraId = args?.get("cameraId") as? String
        if (cameraId.isNullOrBlank()) {
            result.error("BAD_ARGS", "cameraId required", null)
            return
        }
        selectedCameraId = cameraId
        refreshMirrorFlagForSelection()
        try {
            rebindCamera()
            result.success(null)
        } catch (e: Exception) {
            result.error("SELECT_CAMERA_FAILED", e.message ?: "Unknown error", null)
        }
    }

    private fun handleSetRotationOffset(call: MethodCall, result: MethodChannel.Result) {
        val args = call.arguments as? Map<*, *>
        val deg = (args?.get("degrees") as? Number)?.toInt() ?: 0
        rotationOffsetDegrees = normalizeRotationOffset(deg)
        landmarkerHelper.rotationOffsetDegrees = rotationOffsetDegrees
        runOnMain {
            // Optional live preview alignment with calibration (external cameras).
            previewView.rotation = rotationOffsetDegrees.toFloat()
            guideOverlay.rotation = rotationOffsetDegrees.toFloat()
        }
        result.success(null)
    }

    private fun normalizeRotationOffset(deg: Int): Int {
        var d = deg % 360
        if (d < 0) d += 360
        return when (d) {
            0, 90, 180, 270 -> d
            else -> 0
        }
    }

    private fun refreshMirrorFlagForSelection() {
        val id = selectedCameraId
        if (id.isNullOrBlank()) {
            mirrorForFrontCamera = true
            return
        }
        try {
            val cm = context.getSystemService(Context.CAMERA_SERVICE) as CameraManager
            val facing = cm.getCameraCharacteristics(id)
                .get(CameraCharacteristics.LENS_FACING)
            mirrorForFrontCamera = facing == CameraCharacteristics.LENS_FACING_FRONT
        } catch (_: Exception) {
            mirrorForFrontCamera = true
        }
    }

    private fun rebindCamera() {
        val provider = cameraProvider ?: return
        val lifecycleOwner = ProcessLifecycleOwner.get()
        val displayRotation = previewView.display?.rotation ?: Surface.ROTATION_0

        val preview = Preview.Builder()
            .setTargetRotation(displayRotation)
            .build()
            .also { it.setSurfaceProvider(previewView.surfaceProvider) }

        val analysis = ImageAnalysis.Builder()
            .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
            .setOutputImageFormat(ImageAnalysis.OUTPUT_IMAGE_FORMAT_RGBA_8888)
            .setTargetResolution(android.util.Size(640, 480))
            .setTargetRotation(displayRotation)
            .build()

        analysis.setAnalyzer(analysisExecutor) { imageProxy ->
            try {
                processAnalysisFrame(imageProxy)
            } catch (e: Exception) {
                Log.e(tag, "Analyzer error: ${e.message}")
            } finally {
                imageProxy.close()
            }
        }

        val selector = buildCameraSelector(selectedCameraId)
        provider.unbindAll()
        provider.bindToLifecycle(lifecycleOwner, selector, preview, analysis)
        cameraBound = true
    }

    private fun buildCameraSelector(cameraId: String?): CameraSelector {
        if (cameraId.isNullOrBlank()) {
            return CameraSelector.Builder()
                .requireLensFacing(CameraSelector.LENS_FACING_FRONT)
                .build()
        }
        val filter = CameraFilter { cameraInfos ->
            cameraInfos.filter { info ->
                try {
                    Camera2CameraInfo.from(info).cameraId == cameraId
                } catch (_: Throwable) {
                    false
                }
            }
        }
        return CameraSelector.Builder().addCameraFilter(filter).build()
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Utilities
    // ─────────────────────────────────────────────────────────────────────────

    private fun runOnMain(action: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) action()
        else mainHandler.post(action)
    }

    private fun Pair<Float, Float>?.toList(): List<Float>? =
        if (this == null) null else listOf(first, second)

    // ─────────────────────────────────────────────────────────────────────────
    // PlatformView
    // ─────────────────────────────────────────────────────────────────────────

    override fun getView(): View = root

    override fun dispose() {
        cameraBound = false
        isStartingCamera = false
        startRetryCount = 0
        cameraProvider = null
        try { landmarkerHelper.stop() } catch (_: Throwable) {}
        try {
            eventSink = null
            methodChannel.setMethodCallHandler(null)
            eventChannel.setStreamHandler(null)
        } catch (_: Throwable) {}
        try {
            // Drain and recycle the capture buffer.
            captureFrameRef.getAndSet(null)?.bitmap?.recycle()
        } catch (_: Throwable) {}
        try {
            analysisExecutor.shutdownNow()
            captureExecutor.shutdownNow()
        } catch (_: Throwable) {}
        try {
            val future = ProcessCameraProvider.getInstance(context)
            future.addListener(
                { future.get().unbindAll() },
                ContextCompat.getMainExecutor(context),
            )
        } catch (_: Throwable) {}
    }

    // ─────────────────────────────────────────────────────────────────────────
    // GuideOverlayView
    // ─────────────────────────────────────────────────────────────────────────

    private class GuideOverlayView(context: Context) : View(context) {
        private var guideSidePx = 0f
        private var statusColor = "red"

        private val dimPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            color = Color.argb(117, 0, 0, 0)   // ~46% black
        }
        private val clearPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            xfermode = PorterDuffXfermode(PorterDuff.Mode.CLEAR)
        }
        private val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
        }

        fun updateGuide(newSide: Float, newColor: String) {
            guideSidePx = newSide
            statusColor = newColor

            val density = resources.displayMetrics.density
            borderPaint.strokeWidth = 2.5f * density

            val hex = when (newColor) {
                "green"  -> 0x1BFFB0
                "yellow" -> 0xFFD166
                "orange" -> 0xFF8A3D
                else     -> 0xFF5A5F
            }
            borderPaint.color = Color.argb(
                242,
                (hex shr 16) and 0xFF,
                (hex shr 8)  and 0xFF,
                 hex         and 0xFF,
            )
            invalidate()
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val minSide = minOf(width.toFloat(), height.toFloat())
            val side = (if (guideSidePx > 0f) guideSidePx else minSide * 0.70f)
                .coerceAtMost(minSide)
            if (side <= 0f) return

            val cx = width  / 2f
            val cy = height / 2f
            val rect = RectF(cx - side / 2f, cy - side / 2f, cx + side / 2f, cy + side / 2f)
            val radius = 18f * resources.displayMetrics.density

            canvas.drawRect(0f, 0f, width.toFloat(), height.toFloat(), dimPaint)
            canvas.drawRoundRect(rect, radius, radius, clearPaint)
            canvas.drawRoundRect(rect, radius, radius, borderPaint)
        }
    }
}