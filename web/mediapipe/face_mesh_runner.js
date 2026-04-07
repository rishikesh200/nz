// Web-only: camera + MediaPipe FaceMesh runner.
//
// Contract with Flutter (Dart):
// - Flutter sets `window.flutterFaceMeshOnFrame = (payload) => { ... }`
// - Flutter calls `window.nyufazFaceMesh.start(videoElementId)`
// - Flutter calls `window.nyufazFaceMesh.capture()` to get latest JPEG snapshot
//
// Payload shape emitted to Dart:
// {
//   detected: boolean,
//   bbox: [minX,minY,maxX,maxY], // normalized 0..1
//   nose: [x,y] | null,
//   leftEye: [x,y] | null,
//   rightEye: [x,y] | null,
//   forehead: [x,y] | null,
//   chin: [x,y] | null,
//   leftCheek: [x,y] | null,
//   rightCheek: [x,y] | null,
//   imageWidth: number,
//   imageHeight: number,
//   cameraId: string,
//   rotationDegrees: number,
//   appliedRotationDegrees: number
// }

(function () {
  const STATE = {
    started: false,
    stopping: false,
    rafId: null,
    stream: null,
    videoEl: null,
    faceMesh: null,
    lastPayload: null,
    lastJpegDataUrl: null,
    lastCaptureMeta: { imageWidth: 0, imageHeight: 0, bbox: [0, 0, 0, 0] },
    lastSentAt: 0,
    // Throttled debug (Chrome console) — remove or gate if too noisy for production.
    _debugOnResultsSeq: 0,
    _debugOnResultsLastLogMs: 0,
    _debugSendErrCount: 0,
    _debugSendErrLastLogMs: 0,
  };

  const FPS_CAP = 25;
  const MIN_FRAME_INTERVAL_MS = Math.floor(1000 / FPS_CAP);

  function nowMs() {
    return (typeof performance !== "undefined" && performance.now)
      ? performance.now()
      : Date.now();
  }

  function emitFrame(payload) {
    try {
      STATE.lastPayload = payload;
      const cb = window.flutterFaceMeshOnFrame;
      if (typeof cb === "function") cb(payload);
    } catch (_) {
      // Ignore: Dart callback may not be attached yet.
    }
  }

  function getLandmark(landmarks, idx) {
    const p = landmarks && landmarks[idx];
    if (!p) return null;
    const x = typeof p.x === "number" ? p.x : null;
    const y = typeof p.y === "number" ? p.y : null;
    if (x == null || y == null) return null;
    return [x, y];
  }

  // Indices based on MediaPipe FaceMesh landmark map.
  const IDX = {
    nose: 1,
    leftEye: 33,
    rightEye: 263,
    forehead: 10,
    chin: 152,
    leftCheek: 234,
    rightCheek: 454,
  };

  function computeBboxNormalized(landmarks) {
    if (!landmarks || !landmarks.length) return [0, 0, 0, 0];
    let minX = 1, minY = 1, maxX = 0, maxY = 0;
    for (let i = 0; i < landmarks.length; i++) {
      const p = landmarks[i];
      if (!p) continue;
      const x = p.x, y = p.y;
      if (typeof x !== "number" || typeof y !== "number") continue;
      if (x < minX) minX = x;
      if (y < minY) minY = y;
      if (x > maxX) maxX = x;
      if (y > maxY) maxY = y;
    }
    minX = Math.max(0, Math.min(1, minX));
    minY = Math.max(0, Math.min(1, minY));
    maxX = Math.max(0, Math.min(1, maxX));
    maxY = Math.max(0, Math.min(1, maxY));
    return [minX, minY, maxX, maxY];
  }

  function buildJpegDataUrl(videoEl) {
    const w = videoEl.videoWidth || videoEl.width || 0;
    const h = videoEl.videoHeight || videoEl.height || 0;
    if (!w || !h) return null;
    const canvas = document.createElement("canvas");
    canvas.width = w;
    canvas.height = h;
    const ctx = canvas.getContext("2d");
    if (!ctx) return null;
    ctx.drawImage(videoEl, 0, 0, w, h);
    return canvas.toDataURL("image/jpeg", 0.92);
  }

  async function ensureFaceMesh() {
    if (STATE.faceMesh) return STATE.faceMesh;
    if (typeof FaceMesh !== "function") {
      throw new Error("MediaPipe FaceMesh not loaded. Check index.html scripts.");
    }
    const fm = new FaceMesh({
      locateFile: (file) =>
        "https://cdn.jsdelivr.net/npm/@mediapipe/face_mesh/" + file,
    });
    fm.setOptions({
      maxNumFaces: 1,
      refineLandmarks: true,
      minDetectionConfidence: 0.5,
      minTrackingConfidence: 0.5,
    });
    fm.onResults((results) => {
      const faceCount =
        results && results.multiFaceLandmarks
          ? results.multiFaceLandmarks.length
          : 0;
      const landmarks = faceCount ? results.multiFaceLandmarks[0] : null;

      const w =
        (results && results.image && (results.image.videoWidth || results.image.width)) ||
        (STATE.videoEl && (STATE.videoEl.videoWidth || STATE.videoEl.width)) ||
        0;
      const h =
        (results && results.image && (results.image.videoHeight || results.image.height)) ||
        (STATE.videoEl && (STATE.videoEl.videoHeight || STATE.videoEl.height)) ||
        0;

      const debugT = nowMs();
      STATE._debugOnResultsSeq += 1;
      if (
        STATE._debugOnResultsSeq <= 5 ||
        debugT - STATE._debugOnResultsLastLogMs > 2000
      ) {
        STATE._debugOnResultsLastLogMs = debugT;
        console.log("[nyufazFaceMesh] onResults", {
          seq: STATE._debugOnResultsSeq,
          faceCount,
          imageWxH: [w || 0, h || 0],
          videoReadyState: STATE.videoEl ? STATE.videoEl.readyState : -1,
          detected: !!landmarks,
        });
      }

      if (!landmarks) {
        emitFrame({
          detected: false,
          bbox: [0, 0, 0, 0],
          nose: null,
          leftEye: null,
          rightEye: null,
          forehead: null,
          chin: null,
          leftCheek: null,
          rightCheek: null,
          imageWidth: w || 0,
          imageHeight: h || 0,
          cameraId: "",
          rotationDegrees: 0,
          appliedRotationDegrees: 0,
        });
        return;
      }

      const bbox = computeBboxNormalized(landmarks);
      const payload = {
        detected: true,
        bbox,
        nose: getLandmark(landmarks, IDX.nose),
        leftEye: getLandmark(landmarks, IDX.leftEye),
        rightEye: getLandmark(landmarks, IDX.rightEye),
        forehead: getLandmark(landmarks, IDX.forehead),
        chin: getLandmark(landmarks, IDX.chin),
        leftCheek: getLandmark(landmarks, IDX.leftCheek),
        rightCheek: getLandmark(landmarks, IDX.rightCheek),
        imageWidth: w || 0,
        imageHeight: h || 0,
        cameraId: "",
        rotationDegrees: 0,
        appliedRotationDegrees: 0,
      };

      STATE.lastCaptureMeta = {
        imageWidth: payload.imageWidth,
        imageHeight: payload.imageHeight,
        bbox: payload.bbox,
      };

      // Keep a last-good JPEG snapshot buffer for instant capture.
      try {
        if (STATE.videoEl) {
          const jpeg = buildJpegDataUrl(STATE.videoEl);
          if (jpeg) STATE.lastJpegDataUrl = jpeg;
        }
      } catch (_) {
        // Ignore capture buffer errors; live guidance still works.
      }

      emitFrame(payload);
    });
    STATE.faceMesh = fm;
    return fm;
  }

  async function start(videoElementId) {
    if (STATE.started) return;
    STATE.stopping = false;

    console.log('[nyufazFaceMesh] start() called with videoElementId:', videoElementId);

    const el = document.getElementById(videoElementId);
    if (!el) {
      const msg = "Video element not found: " + videoElementId;
      console.error('[nyufazFaceMesh]', msg);
      throw new Error(msg);
    }
    console.log('[nyufazFaceMesh] Found video element:', el, 'tag:', el.tagName);
    STATE.videoEl = el;

    // For iOS Safari: playsInline is required.
    el.autoplay = true;
    el.muted = true;
    el.playsInline = true;

    const constraints = {
      audio: false,
      video: {
        facingMode: "user",
        width: { ideal: 1280 },
        height: { ideal: 720 },
      },
    };

    try {
      console.log('[nyufazFaceMesh] Requesting camera access with constraints:', constraints);
      const stream = await navigator.mediaDevices.getUserMedia(constraints);
      console.log('[nyufazFaceMesh] Camera stream acquired:', stream);
      STATE.stream = stream;
      el.srcObject = stream;

      console.log('[nyufazFaceMesh] Starting video playback...');
      await el.play();
      console.log('[nyufazFaceMesh] Video playback started');

      const fm = await ensureFaceMesh();
      STATE.started = true;
      console.log('[nyufazFaceMesh] MediaPipe FaceMesh initialized, starting frame processing loop');

      const loop = async () => {
        if (!STATE.started || STATE.stopping) return;
        const t = nowMs();
        if (t - STATE.lastSentAt < MIN_FRAME_INTERVAL_MS) {
          STATE.rafId = requestAnimationFrame(loop);
          return;
        }
        STATE.lastSentAt = t;
        try {
          if (STATE.videoEl && STATE.videoEl.readyState >= 2) {
            await fm.send({ image: STATE.videoEl });
          }
        } catch (err) {
          const t = nowMs();
          STATE._debugSendErrCount += 1;
          if (
            STATE._debugSendErrCount <= 3 ||
            t - STATE._debugSendErrLastLogMs > 2000
          ) {
            STATE._debugSendErrLastLogMs = t;
            console.error(
              "[nyufazFaceMesh] fm.send failed:",
              err && err.message ? err.message : err,
              err
            );
          }
        }
        STATE.rafId = requestAnimationFrame(loop);
      };
      STATE.rafId = requestAnimationFrame(loop);
    } catch (err) {
      console.error('[nyufazFaceMesh] start() failed with error:', err);
      console.error('[nyufazFaceMesh] Error name:', err.name);
      console.error('[nyufazFaceMesh] Error message:', err.message);
      // Emit a "not detected" frame so UI doesn't hang.
      emitFrame({
        detected: false,
        bbox: [0, 0, 0, 0],
        nose: null,
        leftEye: null,
        rightEye: null,
        forehead: null,
        chin: null,
        leftCheek: null,
        rightCheek: null,
        imageWidth: 0,
        imageHeight: 0,
        cameraId: "",
        rotationDegrees: 0,
        appliedRotationDegrees: 0,
      });
    }
  }

  async function stop() {
    STATE.stopping = true;
    STATE.started = false;

    if (STATE.rafId != null) {
      try {
        cancelAnimationFrame(STATE.rafId);
      } catch (_) {}
      STATE.rafId = null;
    }

    if (STATE.stream) {
      try {
        const tracks = STATE.stream.getTracks ? STATE.stream.getTracks() : [];
        tracks.forEach((t) => {
          try {
            t.stop();
          } catch (_) {}
        });
      } catch (_) {}
      STATE.stream = null;
    }

    if (STATE.videoEl) {
      try {
        STATE.videoEl.pause();
      } catch (_) {}
      try {
        STATE.videoEl.srcObject = null;
      } catch (_) {}
      STATE.videoEl = null;
    }
  }

  function capture() {
    return {
      dataUrl: STATE.lastJpegDataUrl || null,
      bbox: (STATE.lastCaptureMeta && STATE.lastCaptureMeta.bbox) || [0, 0, 0, 0],
      imageWidth:
        (STATE.lastCaptureMeta && STATE.lastCaptureMeta.imageWidth) || 0,
      imageHeight:
        (STATE.lastCaptureMeta && STATE.lastCaptureMeta.imageHeight) || 0,
    };
  }

  function getLastPayload() {
    return (
      STATE.lastPayload || {
        detected: false,
        bbox: [0, 0, 0, 0],
        nose: null,
        leftEye: null,
        rightEye: null,
        forehead: null,
        chin: null,
        leftCheek: null,
        rightCheek: null,
        imageWidth: 0,
        imageHeight: 0,
        cameraId: "",
        rotationDegrees: 0,
        appliedRotationDegrees: 0,
      }
    );
  }

  window.nyufazFaceMesh = { start, stop, capture, getLastPayload };
})();

