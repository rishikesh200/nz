import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'dart:js' as js;

import 'mediapipe_face_landmarker_android.dart'
    show LandmarkerCapture, LandmarkerFrame, LandmarkerPoint;

class MediapipeFaceLandmarkerWeb {
  MediapipeFaceLandmarkerWeb();

  final _controller = StreamController<LandmarkerFrame?>.broadcast();
  bool _started = false;
  Timer? _poller;
  LandmarkerFrame? _lastEmitted;

  Stream<LandmarkerFrame?> framesNullable() => _controller.stream;

  Future<void> start({required String videoElementId}) async {
    if (_started) return;
    _started = true;

    final runner = js.context['nyufazFaceMesh'];
    if (runner == null) {
      throw StateError('nyufazFaceMesh JS runner not found');
    }
    
    // Give the DOM a moment to stabilize the platform view
    await Future<void>.delayed(const Duration(milliseconds: 100));
    
    try {
      // Call the JS start method - it returns a Promise which we need to handle
      final result = (runner as dynamic).callMethod('start', <dynamic>[videoElementId]);
      // If it's a Promise, we should wait for it
      if (result is! Null && result.toString().contains('Promise')) {
        // For now, just log that we initiated it
        print('[MediapipeFaceLandmarkerWeb] start() initiated for $videoElementId');
      }
    } catch (e) {
      print('[MediapipeFaceLandmarkerWeb] Error calling start: $e');
      _started = false;
      rethrow;
    }

    _poller?.cancel();
    _poller = Timer.periodic(const Duration(milliseconds: 40), (_) {
      try {
        final raw = (runner as dynamic).callMethod('getLastPayload');
        final frame = _parseFramePayload(raw);
        // Avoid spamming the stream with identical instances when nothing changes.
        if (_sameFrame(_lastEmitted, frame)) return;
        _lastEmitted = frame;
        _controller.add(frame);
      } catch (_) {
        // If JS throws (e.g., during teardown), just skip this tick.
      }
    });
  }

  Future<void> stop() async {
    if (!_started) return;
    _started = false;
    _poller?.cancel();
    _poller = null;

    try {
      final runner = js.context['nyufazFaceMesh'];
      if (runner != null) {
        (runner as dynamic).callMethod('stop', const <dynamic>[]);
      }
    } catch (_) {}
  }

  Future<void> dispose() async {
    await stop();
    await _controller.close();
  }

  Future<LandmarkerCapture> capture() async {
    final runner = js.context['nyufazFaceMesh'];
    if (runner == null) {
      throw StateError('nyufazFaceMesh JS runner not found');
    }

    final raw = (runner as dynamic).callMethod('capture', const <dynamic>[]);
    final dataUrl = (raw is Map ? raw['dataUrl'] : (raw as dynamic)['dataUrl'])
            as String? ??
        '';
    final bboxRaw = raw is Map ? raw['bbox'] : (raw as dynamic)['bbox'];
    final imageWidth =
        ((raw is Map ? raw['imageWidth'] : (raw as dynamic)['imageWidth'])
                as num?)
            ?.toInt() ??
            0;
    final imageHeight =
        ((raw is Map ? raw['imageHeight'] : (raw as dynamic)['imageHeight'])
                as num?)
            ?.toInt() ??
            0;

    if (bboxRaw is! List || bboxRaw.length < 4) {
      throw StateError('capture returned invalid bbox');
    }
    final bbox = bboxRaw
        .take(4)
        .map((e) => (e as num).toDouble())
        .toList(growable: false);

    if (!dataUrl.startsWith('data:image/jpeg;base64,')) {
      throw StateError('capture returned invalid dataUrl');
    }
    final b64 = dataUrl.substring('data:image/jpeg;base64,'.length);
    final bytes = base64Decode(b64);

    return LandmarkerCapture(
      jpegBytes: Uint8List.fromList(bytes),
      bbox: bbox,
      imageWidth: imageWidth,
      imageHeight: imageHeight,
    );
  }

  LandmarkerFrame? _parseFramePayload(dynamic payload) {
    final detected = payload is Map ? payload['detected'] : (payload as dynamic)['detected'];
    if (detected == false) return null;

    final bboxRaw = payload is Map ? payload['bbox'] : (payload as dynamic)['bbox'];
    if (bboxRaw is! List || bboxRaw.length < 4) return null;
    final bbox = bboxRaw
        .take(4)
        .map((e) => (e as num).toDouble())
        .toList(growable: false);

    LandmarkerPoint? pt(dynamic raw) {
      if (raw is! List || raw.length < 2) return null;
      return LandmarkerPoint(
        x: (raw[0] as num).toDouble(),
        y: (raw[1] as num).toDouble(),
      );
    }

    return LandmarkerFrame(
      bbox: bbox,
      nose: pt(payload is Map ? payload['nose'] : (payload as dynamic)['nose']),
      leftEye: pt(payload is Map ? payload['leftEye'] : (payload as dynamic)['leftEye']),
      rightEye: pt(payload is Map ? payload['rightEye'] : (payload as dynamic)['rightEye']),
      forehead: pt(payload is Map ? payload['forehead'] : (payload as dynamic)['forehead']),
      chin: pt(payload is Map ? payload['chin'] : (payload as dynamic)['chin']),
      leftCheek: pt(payload is Map ? payload['leftCheek'] : (payload as dynamic)['leftCheek']),
      rightCheek: pt(payload is Map ? payload['rightCheek'] : (payload as dynamic)['rightCheek']),
      imageWidth: ((payload is Map ? payload['imageWidth'] : (payload as dynamic)['imageWidth']) as num?)?.toInt() ?? 0,
      imageHeight: ((payload is Map ? payload['imageHeight'] : (payload as dynamic)['imageHeight']) as num?)?.toInt() ?? 0,
      cameraId: ((payload is Map ? payload['cameraId'] : (payload as dynamic)['cameraId']) as String?) ?? '',
      rotationDegrees: ((payload is Map ? payload['rotationDegrees'] : (payload as dynamic)['rotationDegrees']) as num?)?.toInt() ?? 0,
      appliedRotationDegrees:
          ((payload is Map ? payload['appliedRotationDegrees'] : (payload as dynamic)['appliedRotationDegrees']) as num?)?.toInt() ?? 0,
    );
  }

  bool _sameFrame(LandmarkerFrame? a, LandmarkerFrame? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return a == b;
    if (a.imageWidth != b.imageWidth || a.imageHeight != b.imageHeight) return false;
    if (a.bbox.length != b.bbox.length) return false;
    for (var i = 0; i < a.bbox.length; i++) {
      if ((a.bbox[i] - b.bbox[i]).abs() > 1e-6) return false;
    }
    bool ptEq(LandmarkerPoint? p, LandmarkerPoint? q) =>
        p == null && q == null ||
        (p != null && q != null && (p.x - q.x).abs() < 1e-6 && (p.y - q.y).abs() < 1e-6);
    return ptEq(a.nose, b.nose) &&
        ptEq(a.leftEye, b.leftEye) &&
        ptEq(a.rightEye, b.rightEye) &&
        ptEq(a.forehead, b.forehead) &&
        ptEq(a.chin, b.chin) &&
        ptEq(a.leftCheek, b.leftCheek) &&
        ptEq(a.rightCheek, b.rightCheek);
  }
}

