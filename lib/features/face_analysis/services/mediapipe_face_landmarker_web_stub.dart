import 'dart:async';

import 'mediapipe_face_landmarker_android.dart'
    show LandmarkerCapture, LandmarkerFrame;

class MediapipeFaceLandmarkerWeb {
  Stream<LandmarkerFrame?> framesNullable() => const Stream<LandmarkerFrame?>.empty();

  Future<void> start({required String videoElementId}) async {
    throw UnsupportedError('MediapipeFaceLandmarkerWeb is Web-only');
  }

  Future<void> stop() async {}

  Future<void> dispose() async {}

  Future<LandmarkerCapture> capture() async {
    throw UnsupportedError('MediapipeFaceLandmarkerWeb is Web-only');
  }
}

