package com.example.nyufaz.facelandmarker

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Matrix
import android.os.SystemClock
import androidx.annotation.VisibleForTesting
import androidx.camera.core.ImageAnalysis
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.framework.image.MPImage
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.core.Delegate
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.facelandmarker.FaceLandmarker
import com.google.mediapipe.tasks.vision.facelandmarker.FaceLandmarkerResult
import com.google.mediapipe.tasks.vision.facelandmarker.FaceLandmarker.FaceLandmarkerOptions

/**
 * Minimal helper for MediaPipe Tasks Vision FaceLandmarker in LIVE_STREAM mode.
 *
 * It converts CameraX RGBA frames (ImageAnalysis.OUTPUT_IMAGE_FORMAT_RGBA_8888) into Bitmap,
 * applies rotation/flip to match the preview direction, and runs face landmarker async.
 */
class FaceLandmarkerHelper(
    private val context: Context,
    private val listener: LandmarkerListener,
    private val delegate: Int = DELEGATE_CPU,
    private val maxNumFaces: Int = DEFAULT_NUM_FACES,
    private val minFaceDetectionConfidence: Float = DEFAULT_FACE_DETECTION_CONFIDENCE,
    private val minFaceTrackingConfidence: Float = DEFAULT_FACE_TRACKING_CONFIDENCE,
    private val minFacePresenceConfidence: Float = DEFAULT_FACE_PRESENCE_CONFIDENCE,
) {
    private var faceLandmarker: FaceLandmarker? = null
    private var isRunning: Boolean = false

    /** Added to sensor [ImageProxy.imageInfo.rotationDegrees] for MediaPipe input (0/90/180/270). */
    @Volatile
    var rotationOffsetDegrees: Int = 0
        set(value) {
            field = ((value % 360) + 360) % 360
        }

    fun start(runningMode: RunningMode = RunningMode.LIVE_STREAM) {
        if (isRunning) return

        val baseOptionBuilder = BaseOptions.builder()
        when (delegate) {
            DELEGATE_CPU -> baseOptionBuilder.setDelegate(Delegate.CPU)
            DELEGATE_GPU -> baseOptionBuilder.setDelegate(Delegate.GPU)
        }
        baseOptionBuilder.setModelAssetPath(MP_FACE_LANDMARKER_TASK)

        val optionsBuilder = FaceLandmarkerOptions.builder()
            .setBaseOptions(baseOptionBuilder.build())
            .setMinFaceDetectionConfidence(minFaceDetectionConfidence)
            .setMinTrackingConfidence(minFaceTrackingConfidence)
            .setMinFacePresenceConfidence(minFacePresenceConfidence)
            .setNumFaces(maxNumFaces)
            .setOutputFaceBlendshapes(false)
            .setRunningMode(runningMode)

        // Only LIVE_STREAM needs listeners.
        optionsBuilder
            .setResultListener(this::onResult)
            .setErrorListener(this::onError)

        faceLandmarker = FaceLandmarker.createFromOptions(context, optionsBuilder.build())
        isRunning = faceLandmarker != null
    }

    fun stop() {
        faceLandmarker?.close()
        faceLandmarker = null
        isRunning = false
    }

    /**
     * Called for each frame from CameraX ImageAnalysis.
     *
     * IMPORTANT: ImageAnalysis must be configured with OUTPUT_IMAGE_FORMAT_RGBA_8888,
     * otherwise the conversion to Bitmap will be invalid.
     */
    fun detectLiveStream(imageProxy: androidx.camera.core.ImageProxy, isFrontCamera: Boolean) {
        if (!isRunning || faceLandmarker == null) return

        val frameTime = SystemClock.uptimeMillis()
        val rotationDegrees = imageProxy.imageInfo.rotationDegrees
        val appliedRotationDegrees =
            ((rotationDegrees + rotationOffsetDegrees) % 360 + 360) % 360
        val w = imageProxy.width
        val h = imageProxy.height

        // Copy out RGBA pixels into a bitmap.
        //
        // NOTE: CameraX ImageProxy rows can have padding (rowStride > w * pixelStride),
        // and ByteBuffer positions/capacity can vary by device. We build pixels
        // using absolute ByteBuffer reads to avoid "Buffer not large enough..."
        // crashes.
        val bitmap = Bitmap.createBitmap(
            w,
            h,
            Bitmap.Config.ARGB_8888
        )

        val plane = imageProxy.planes[0]
        val pixelStride = plane.pixelStride
        val rowStride = plane.rowStride

        val buffer = plane.buffer.duplicate()
        buffer.rewind()

        val capacity = buffer.capacity()
        val pixels = IntArray(w * h)

        // Expected format: OUTPUT_IMAGE_FORMAT_RGBA_8888 => bytes are RGBA.
        for (y in 0 until h) {
            val rowStart = y * rowStride
            for (x in 0 until w) {
                val i = rowStart + x * pixelStride

                // Safety: if the device reports a stride larger than the backing buffer,
                // we skip the pixel rather than throwing.
                if (i < 0 || i + 3 >= capacity) {
                    pixels[y * w + x] = 0
                    continue
                }

                val r = buffer.get(i).toInt() and 0xFF
                val g = buffer.get(i + 1).toInt() and 0xFF
                val b = buffer.get(i + 2).toInt() and 0xFF
                val a = buffer.get(i + 3).toInt() and 0xFF

                pixels[y * w + x] = (a shl 24) or (r shl 16) or (g shl 8) or b
            }
        }

        bitmap.setPixels(pixels, 0, w, 0, 0, w, h)

        val matrix = Matrix().apply {
            // Rotate the frame received from the camera (sensor + user calibration offset).
            postRotate(appliedRotationDegrees.toFloat())
            if (isFrontCamera) {
                postScale(-1f, 1f, w.toFloat(), h.toFloat())
            }
        }

        val rotatedBitmap = Bitmap.createBitmap(
            bitmap,
            0,
            0,
            bitmap.width,
            bitmap.height,
            matrix,
            true
        )
        bitmap.recycle()

        val mpImage: MPImage = BitmapImageBuilder(rotatedBitmap).build()
        detectAsync(mpImage, frameTime)
    }

    @VisibleForTesting
    internal fun detectAsync(mpImage: MPImage, frameTime: Long) {
        faceLandmarker?.detectAsync(mpImage, frameTime)
    }

    private fun onResult(result: FaceLandmarkerResult, input: MPImage) {
        val landmarks = result.faceLandmarks()
        if (landmarks == null || landmarks.isEmpty()) {
            listener.onEmpty()
            return
        }

        val face = landmarks[0]
        val bbox = computeNormalizedBBox(face)

        // Extract just the indices we need for React parity guidance.
        fun p(i: Int): Pair<Float, Float>? {
            if (i < 0 || i >= face.size) return null
            val lm = face[i]
            return Pair(lm.x(), lm.y())
        }

        val nose = p(1)
        val leftEye = p(33)
        val rightEye = p(263)
        val forehead = p(10)
        val chin = p(152)
        val leftCheek = p(234)
        val rightCheek = p(454)

        listener.onResult(
            LandmarkerFrame(
                bbox = bbox, // [minX, minY, maxX, maxY] in normalized coords
                nose = nose,
                leftEye = leftEye,
                rightEye = rightEye,
                forehead = forehead,
                chin = chin,
                leftCheek = leftCheek,
                rightCheek = rightCheek,
                imageWidth = input.width,
                imageHeight = input.height,
            )
        )
    }

    private fun onError(error: RuntimeException) {
        listener.onError(error.message ?: "FaceLandmarker error")
    }

    private fun computeNormalizedBBox(
        faceLandmarks: List<com.google.mediapipe.tasks.components.containers.NormalizedLandmark>
    ): List<Float> {
        var minX = Float.POSITIVE_INFINITY
        var minY = Float.POSITIVE_INFINITY
        var maxX = Float.NEGATIVE_INFINITY
        var maxY = Float.NEGATIVE_INFINITY

        for (lm in faceLandmarks) {
            minX = kotlin.math.min(minX, lm.x())
            minY = kotlin.math.min(minY, lm.y())
            maxX = kotlin.math.max(maxX, lm.x())
            maxY = kotlin.math.max(maxY, lm.y())
        }

        if (!minX.isFinite() || !minY.isFinite() || !maxX.isFinite() || !maxY.isFinite()) {
            return listOf(0f, 0f, 0f, 0f)
        }
        return listOf(minX, minY, maxX, maxY)
    }

    companion object {
        const val MP_FACE_LANDMARKER_TASK = "face_landmarker.task"

        const val DELEGATE_CPU = 0
        const val DELEGATE_GPU = 1

        const val DEFAULT_FACE_DETECTION_CONFIDENCE = 0.5f
        const val DEFAULT_FACE_TRACKING_CONFIDENCE = 0.5f
        const val DEFAULT_FACE_PRESENCE_CONFIDENCE = 0.5f
        const val DEFAULT_NUM_FACES = 1
    }
}

data class LandmarkerFrame(
    val bbox: List<Float>, // [minX, minY, maxX, maxY] normalized
    val nose: Pair<Float, Float>?,
    val leftEye: Pair<Float, Float>?,
    val rightEye: Pair<Float, Float>?,
    val forehead: Pair<Float, Float>?,
    val chin: Pair<Float, Float>?,
    val leftCheek: Pair<Float, Float>?,
    val rightCheek: Pair<Float, Float>?,
    val imageWidth: Int,
    val imageHeight: Int,
)

interface LandmarkerListener {
    fun onError(error: String)
    fun onResult(frame: LandmarkerFrame)
    fun onEmpty() {}
}

