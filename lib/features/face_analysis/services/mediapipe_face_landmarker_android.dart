import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/services.dart';

/// Android-only bridge for native CameraX + MediaPipe FaceLandmarker.
///
/// Native sends a small guidance payload (bbox + a few key landmark points)
/// over an EventChannel, and supports capturing JPEG bytes via a MethodChannel.
class MediapipeFaceLandmarkerAndroid {
  MediapipeFaceLandmarkerAndroid({
    this.eventChannelName = 'face_landmarker_camera/events',
    this.methodChannelName = 'face_landmarker_camera/methods',
  })  : _eventChannel = EventChannel(eventChannelName),
        _methodChannel = MethodChannel(methodChannelName);

  final String eventChannelName;
  final String methodChannelName;

  final EventChannel _eventChannel;
  final MethodChannel _methodChannel;

  Stream<LandmarkerFrame> frames() {
    if (!Platform.isAndroid) {
      throw UnsupportedError('MediapipeFaceLandmarkerAndroid is Android-only');
    }

    return _eventChannel
        .receiveBroadcastStream()
        .map(_parseFramePayload)
        .where((e) => e != null)
        .map((e) => e!);
  }

  /// Same stream as [frames], but also emits `null` events when no face is detected.
  ///
  /// Useful for toggling UI state (Face Detected checkbox, reset countdown, etc).
  Stream<LandmarkerFrame?> framesNullable() {
    if (!Platform.isAndroid) {
      throw UnsupportedError('MediapipeFaceLandmarkerAndroid is Android-only');
    }
    return _eventChannel.receiveBroadcastStream().map(_parseFramePayload);
  }

  Future<List<NativeCameraInfo>> getCameras() async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('MediapipeFaceLandmarkerAndroid is Android-only');
    }
    try {
      final raw = await _methodChannel.invokeMethod<List<dynamic>>('getCameras');
      final list = raw ?? const <dynamic>[];
      return list
          .whereType<Map>()
          .map((m) => NativeCameraInfo.fromMap(Map<dynamic, dynamic>.from(m)))
          .toList(growable: false);
    } on MissingPluginException {
      return const <NativeCameraInfo>[];
    } on PlatformException {
      return const <NativeCameraInfo>[];
    } catch (_) {
      return const <NativeCameraInfo>[];
    }
  }

  Future<void> selectCamera(String cameraId) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('MediapipeFaceLandmarkerAndroid is Android-only');
    }
    try {
      await _methodChannel.invokeMethod<void>('selectCamera', <String, dynamic>{
        'cameraId': cameraId,
      });
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    } catch (_) {
      return;
    }
  }

  Future<void> setRotationOffsetDegrees(int degrees) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('MediapipeFaceLandmarkerAndroid is Android-only');
    }
    try {
      await _methodChannel.invokeMethod<void>(
        'setRotationOffsetDegrees',
        <String, dynamic>{'degrees': degrees},
      );
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    } catch (_) {
      return;
    }
  }

  Future<LandmarkerCapture> capture() async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('MediapipeFaceLandmarkerAndroid is Android-only');
    }

    final raw = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>(
      'capture',
    );
    if (raw == null) {
      throw StateError('capture returned null');
    }

    final bytesRaw = raw['jpegBytes'];
    final bboxRaw = raw['bbox'];
    final imageWidth = raw['imageWidth'] as int?;
    final imageHeight = raw['imageHeight'] as int?;

    final bytes = bytesRaw is Uint8List
        ? bytesRaw
        : bytesRaw is List
            ? Uint8List.fromList(bytesRaw.cast<int>())
            : null;

    if (bytes == null) {
      throw StateError('capture returned invalid jpegBytes type');
    }
    if (bboxRaw is! List || bboxRaw.length < 4) {
      throw StateError('capture returned invalid bbox');
    }

    final bbox = bboxRaw
        .take(4)
        .map((e) => (e as num).toDouble())
        .toList(growable: false);

    return LandmarkerCapture(
      jpegBytes: bytes,
      bbox: bbox,
      imageWidth: imageWidth ?? 0,
      imageHeight: imageHeight ?? 0,
    );
  }

  /// Updates the native overlay guide (drawn above the CameraX preview).
  ///
  /// This is used because on some devices/Flutter builds, Flutter widgets drawn
  /// on top of a PlatformView surface may not be visible reliably.
  Future<void> updateGuide({
    required double guideSidePx,
    required String statusColor,
  }) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('MediapipeFaceLandmarkerAndroid is Android-only');
    }

    try {
      await _methodChannel.invokeMethod<void>('updateGuide', <String, dynamic>{
        'guideSidePx': guideSidePx,
        'statusColor': statusColor,
      });
    } on MissingPluginException {
      // Platform view / channel not ready or already disposed.
      return;
    } on PlatformException {
      // Native side rejected the call (e.g., camera surface torn down).
      return;
    } catch (_) {
      return;
    }
  }

  /// Ensures native PlatformView resources are released when leaving scan flow.
  Future<void> dispose() async {
    if (!Platform.isAndroid) return;
    try {
      await _methodChannel.invokeMethod<void>('dispose');
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    } catch (_) {
      return;
    }
  }

  LandmarkerFrame? _parseFramePayload(dynamic payload) {
    if (payload is! Map) return null;
    if (payload['detected'] == false) {
      return null;
    }

    final bboxRaw = payload['bbox'];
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
      nose: pt(payload['nose']),
      leftEye: pt(payload['leftEye']),
      rightEye: pt(payload['rightEye']),
      forehead: pt(payload['forehead']),
      chin: pt(payload['chin']),
      leftCheek: pt(payload['leftCheek']),
      rightCheek: pt(payload['rightCheek']),
      imageWidth: (payload['imageWidth'] ?? 0) as int,
      imageHeight: (payload['imageHeight'] ?? 0) as int,
      cameraId: (payload['cameraId'] as String?) ?? '',
      rotationDegrees: (payload['rotationDegrees'] as int?) ?? 0,
      appliedRotationDegrees: (payload['appliedRotationDegrees'] as int?) ?? 0,
    );
  }
}

class NativeCameraInfo {
  const NativeCameraInfo({
    required this.cameraId,
    required this.label,
    required this.lensFacing,
  });

  final String cameraId;
  final String label;
  final String lensFacing; // front/back/external/unknown

  static NativeCameraInfo fromMap(Map<dynamic, dynamic> map) {
    return NativeCameraInfo(
      cameraId: (map['cameraId'] as String?) ?? '',
      label: (map['label'] as String?) ?? '',
      lensFacing: (map['lensFacing'] as String?) ?? 'unknown',
    );
  }
}

class LandmarkerPoint {
  const LandmarkerPoint({required this.x, required this.y});
  final double x; // normalized 0..1
  final double y; // normalized 0..1
}

class LandmarkerFrame {
  const LandmarkerFrame({
    required this.bbox,
    required this.nose,
    required this.leftEye,
    required this.rightEye,
    required this.forehead,
    required this.chin,
    required this.leftCheek,
    required this.rightCheek,
    required this.imageWidth,
    required this.imageHeight,
    required this.cameraId,
    required this.rotationDegrees,
    required this.appliedRotationDegrees,
  });

  /// [minX, minY, maxX, maxY] normalized 0..1
  final List<double> bbox;
  final LandmarkerPoint? nose;
  final LandmarkerPoint? leftEye;
  final LandmarkerPoint? rightEye;
  final LandmarkerPoint? forehead;
  final LandmarkerPoint? chin;
  final LandmarkerPoint? leftCheek;
  final LandmarkerPoint? rightCheek;

  final int imageWidth;
  final int imageHeight;

  /// Optional debug fields (may be empty/zero if native doesn't send them).
  final String cameraId;
  final int rotationDegrees;
  final int appliedRotationDegrees;
}

class LandmarkerCapture {
  const LandmarkerCapture({
    required this.jpegBytes,
    required this.bbox,
    required this.imageWidth,
    required this.imageHeight,
  });

  final Uint8List jpegBytes;
  final List<double> bbox; // [minX, minY, maxX, maxY] normalized 0..1
  final int imageWidth;
  final int imageHeight;
}

