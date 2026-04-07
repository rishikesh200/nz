import 'dart:math' as math;

import 'mediapipe_face_landmarker_android.dart';

enum CapturePose {
  left,
  right,
}

class GuideBounds {
  const GuideBounds({
    required this.centerX,
    required this.centerY,
    required this.width,
    required this.height,
  });

  final double centerX;
  final double centerY;
  final double width;
  final double height;
}

class FaceGuidance {
  const FaceGuidance({
    required this.statusColor,
    required this.message,
    required this.isInsideFrame,
    required this.isFaceNear,
    required this.isFaceStraight,
    required this.alignmentScore,
    required this.maxScore,
    required this.eyeDistanceNormalized,
    required this.eyeAngleDeg,
  });

  final String statusColor; // 'green' | 'yellow' | 'red' | 'orange'
  final String message;

  final bool isInsideFrame;
  final bool isFaceNear;
  final bool isFaceStraight;

  final int alignmentScore;
  final int maxScore;
  final double eyeDistanceNormalized;
  final double eyeAngleDeg;
}

class FaceCropBox {
  const FaceCropBox({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  final int x;
  final int y;
  final int width;
  final int height;
}

String _deviceTypeFromScreenWidthPx(double screenWidthPx) {
  if (screenWidthPx < 768) return 'mobile';
  if (screenWidthPx < 1024) return 'tablet';
  if (screenWidthPx < 1440) return 'small-laptop';
  return 'desktop';
}

double _minDistanceThreshold(String deviceType) {
  return switch (deviceType) {
    'mobile' => 0.12,
    'tablet' => 0.13,
    'small-laptop' => 0.14,
    _ => 0.15, // desktop
  };
}

double _maxDistanceThreshold(String deviceType) {
  return switch (deviceType) {
    'mobile' => 0.38,
    'tablet' => 0.39,
    'small-laptop' => 0.40,
    _ => 0.41, // desktop
  };
}

GuideBounds calculateGuideBounds({
  required double videoWidth,
  required double videoHeight,
  required double screenWidthPx,
}) {
  final deviceType = _deviceTypeFromScreenWidthPx(screenWidthPx);
  final minDimension = math.min(videoWidth, videoHeight);

  final squareSizeMultiplier = switch (deviceType) {
    'mobile' => 0.70,
    'tablet' => 0.68,
    'small-laptop' => 0.66,
    _ => 0.65, // desktop
  };

  final squareSize = minDimension * squareSizeMultiplier;
  return GuideBounds(
    centerX: videoWidth / 2,
    centerY: videoHeight / 2,
    width: squareSize,
    height: squareSize,
  );
}

FaceGuidance calculateFaceGuidance({
  required LandmarkerFrame frame,
  required GuideBounds ovalBounds,
  required bool lightingOk,
  required String lightingMessage,
  required double screenWidthPx,
  required double videoWidth,
  required double videoHeight,
}) {
  const defaultLightingMessage = 'Improve lighting – move to a brighter area';
  final lightingMsg =
      lightingMessage.trim().isNotEmpty ? lightingMessage : defaultLightingMessage;

  // React: treat missing landmarks like "no landmarks".
  if (frame.nose == null ||
      frame.leftEye == null ||
      frame.rightEye == null ||
      frame.forehead == null ||
      frame.chin == null ||
      frame.leftCheek == null ||
      frame.rightCheek == null) {
    return FaceGuidance(
      isInsideFrame: false,
      statusColor: lightingOk ? 'red' : 'orange',
      message: lightingOk ? 'Position your face' : lightingMsg,
      alignmentScore: 0,
      maxScore: 5,
      isFaceNear: false,
      isFaceStraight: false,
      eyeDistanceNormalized: 0,
      eyeAngleDeg: 0,
    );
  }

  final deviceType = _deviceTypeFromScreenWidthPx(screenWidthPx);
  final minDistanceThreshold = _minDistanceThreshold(deviceType);
  final maxDistanceThreshold = _maxDistanceThreshold(deviceType);

  // All points below are normalized 0..1.
  final nose = frame.nose!;
  final leftEye = frame.leftEye!;
  final rightEye = frame.rightEye!;
  final forehead = frame.forehead!;
  final chin = frame.chin!;
  final leftCheek = frame.leftCheek!;
  final rightCheek = frame.rightCheek!;

  final messages = <String>[];
  var alignmentScore = 0;
  const maxScore = 5;

  // 1. Face Position (Centering): nose within 40% of width => within 0.2 normalized.
  const centerThresholdNormalized = 0.2;
  final noseOffsetNormalized = (nose.x - 0.5).abs();
  if (noseOffsetNormalized > centerThresholdNormalized) {
    // React uses nose.x < centerX => "Move face left", else right.
    messages.add(nose.x < 0.5 ? 'Move face left' : 'Move face right');
  } else {
    alignmentScore++;
  }

  // 2. Face Distance: eye distance normalized thresholds.
  final eyeDistanceNormalized = (rightEye.x - leftEye.x).abs();
  if (eyeDistanceNormalized < minDistanceThreshold) {
    messages.add('Move closer');
  } else if (eyeDistanceNormalized > maxDistanceThreshold) {
    messages.add('Move a little farther');
  } else {
    alignmentScore++;
  }

  // 3. Head Tilt: eye angle between eyes.
  const tiltThresholdDeg = 14.0;
  final eyeAngleDeg = math.atan2(rightEye.y - leftEye.y, rightEye.x - leftEye.x) *
      (180 / math.pi);
  if (eyeAngleDeg > tiltThresholdDeg) {
    messages.add('Tilt head right');
  } else if (eyeAngleDeg < -tiltThresholdDeg) {
    messages.add('Tilt head left');
  } else {
    alignmentScore++;
  }

  // 4. Face Height: compare nose Y relative to forehead + chin.
  final faceHeight = (chin.y - forehead.y).abs();
  if (faceHeight > 1e-6) {
    final noseRelativeY = (nose.y - forehead.y) / faceHeight;
    if (noseRelativeY < 0.35) {
      messages.add('Lower your head');
    } else if (noseRelativeY > 0.55) {
      messages.add('Raise your head');
    } else {
      alignmentScore++;
    }
  }

  // 5. Fit Inside Rounded Rectangle Guide: forehead/chin/cheeks all inside.
  bool allInsideGuide = true;
  double rectLeft = ovalBounds.centerX - ovalBounds.width / 2;
  double rectRight = ovalBounds.centerX + ovalBounds.width / 2;
  double rectTop = ovalBounds.centerY - ovalBounds.height / 2;
  double rectBottom = ovalBounds.centerY + ovalBounds.height / 2;

  // Convert normalized points to pixel points for inside check (React does pixel math).
  bool pointInside({required LandmarkerPoint p}) {
    final px = p.x * videoWidth;
    final py = p.y * videoHeight;
    return px >= rectLeft &&
        px <= rectRight &&
        py >= rectTop &&
        py <= rectBottom;
  }

  allInsideGuide =
      pointInside(p: forehead) &&
      pointInside(p: chin) &&
      pointInside(p: leftCheek) &&
      pointInside(p: rightCheek);

  if (allInsideGuide && messages.isEmpty) {
    alignmentScore++;
  }

  // Lighting-not-ok branch mirrors React (statusColor=orange).
  if (!lightingOk) {
    final isFaceNear = eyeDistanceNormalized >= minDistanceThreshold &&
        eyeDistanceNormalized <= maxDistanceThreshold;
    final isFaceStraight = eyeAngleDeg.abs() <= 10;
    return FaceGuidance(
      isInsideFrame: false,
      statusColor: 'orange',
      message: lightingMsg,
      alignmentScore: alignmentScore,
      maxScore: maxScore,
      isFaceNear: isFaceNear,
      isFaceStraight: isFaceStraight,
      eyeDistanceNormalized: eyeDistanceNormalized,
      eyeAngleDeg: eyeAngleDeg,
    );
  }

  // Determine statusColor + message (React).
  String statusColor = 'red';
  String message = 'Position your face';

  final distanceMessage = messages
      .firstWhere((m) => m == 'Move closer' || m == 'Move a little farther',
          orElse: () => '');
  final prioritizedMessage = distanceMessage.isEmpty ? null : distanceMessage;

  if (alignmentScore >= 4 && allInsideGuide && messages.isEmpty) {
    statusColor = 'green';
    message = 'Perfect alignment!';
  } else if (alignmentScore >= 3 && messages.length <= 1) {
    statusColor = 'yellow';
    message = prioritizedMessage ?? messages.firstOrNull ?? 'Move a little farther';
  } else {
    statusColor = 'red';
    if (prioritizedMessage != null) {
      message = prioritizedMessage;
    } else {
      final positionMsg = messages.where((m) => m.contains('Move face')).firstOrNull;
      final tiltMsg = messages.where((m) => m.contains('Tilt head')).firstOrNull;
      final heightMsg = messages.where((m) => m.contains('head')).firstOrNull;

      message = positionMsg ?? tiltMsg ?? heightMsg ?? messages.firstOrNull ?? 'Adjust your position';
    }
  }

  final isFaceNear = eyeDistanceNormalized >= minDistanceThreshold &&
      eyeDistanceNormalized <= maxDistanceThreshold;
  const straightThresholdDeg = 10.0;
  final isFaceStraight = eyeAngleDeg.abs() <= straightThresholdDeg;

  return FaceGuidance(
    isInsideFrame: allInsideGuide && alignmentScore >= 4,
    statusColor: statusColor,
    message: message,
    alignmentScore: alignmentScore,
    maxScore: maxScore,
    isFaceNear: isFaceNear,
    isFaceStraight: isFaceStraight,
    eyeDistanceNormalized: eyeDistanceNormalized,
    eyeAngleDeg: eyeAngleDeg,
  );
}

FaceGuidance calculateSideFaceGuidance({
  required LandmarkerFrame frame,
  required CapturePose targetPose,
  required bool lightingOk,
  required String lightingMessage,
}) {
  const defaultLightingMessage = 'Improve lighting – move to a brighter area';
  final lightingMsg =
      lightingMessage.trim().isNotEmpty ? lightingMessage : defaultLightingMessage;

  if (frame.bbox.length < 4 ||
      frame.nose == null ||
      frame.leftEye == null ||
      frame.rightEye == null) {
    return FaceGuidance(
      isInsideFrame: false,
      statusColor: lightingOk ? 'red' : 'orange',
      message: lightingOk
          ? (targetPose == CapturePose.left
              ? 'Turn your head to the right'
              : 'Turn your head to the left')
          : lightingMsg,
      alignmentScore: 0,
      maxScore: 0,
      isFaceNear: false,
      isFaceStraight: false,
      eyeDistanceNormalized: 0,
      eyeAngleDeg: 0,
    );
  }

  // React: constants
  const frontOffset = 0.12;
  const sideOffset = 0.14;
  const maxHeadTiltDeg = 18.0;

  final minX = frame.bbox[0];
  final maxX = frame.bbox[2];
  // minY/maxY aren't needed for the side guidance math since it only uses
  // noseX/eye positions and the horizontal offset ratio derived from minX/maxX.

  final faceWidth = maxX - minX;
  final faceCenterX = (minX + maxX) / 2;

  final nose = frame.nose!;
  final leftEye = frame.leftEye!;
  final rightEye = frame.rightEye!;

  final noseOffsetFromCenter = nose.x - faceCenterX;
  final offsetRatio = faceWidth > 0 ? noseOffsetFromCenter / faceWidth : 0.0;

  final rollDeg = math.atan2(rightEye.y - leftEye.y, rightEye.x - leftEye.x) *
      (180 / math.pi);

  if (rollDeg.abs() > maxHeadTiltDeg) {
    return FaceGuidance(
      isInsideFrame: false,
      statusColor: 'red',
      message: 'Keep head level',
      alignmentScore: 0,
      maxScore: 0,
      isFaceNear: true,
      isFaceStraight: false,
      eyeDistanceNormalized: 0,
      eyeAngleDeg: rollDeg,
    );
  }

  final eyeMidY = (leftEye.y + rightEye.y) / 2;
  final noseOffsetY = (nose.y - eyeMidY).abs();
  if (noseOffsetY > 0.2) {
    return FaceGuidance(
      isInsideFrame: false,
      statusColor: 'red',
      message: 'Keep head level',
      alignmentScore: 0,
      maxScore: 0,
      isFaceNear: true,
      isFaceStraight: false,
      eyeDistanceNormalized: 0,
      eyeAngleDeg: rollDeg,
    );
  }

  final isLeftProfile = offsetRatio > sideOffset;
  final isRightProfile = offsetRatio < -sideOffset;
  final isFront = offsetRatio.abs() <= frontOffset;

  if (targetPose == CapturePose.left) {
    if (isLeftProfile) {
      return FaceGuidance(
        isInsideFrame: true,
        statusColor: 'green',
        message: 'Perfect! Hold still.',
        alignmentScore: 0,
        maxScore: 0,
        isFaceNear: true,
        isFaceStraight: true,
        eyeDistanceNormalized: 0,
        eyeAngleDeg: rollDeg,
      );
    }
    if (isFront) {
      return FaceGuidance(
        isInsideFrame: false,
        statusColor: 'yellow',
        message: 'Turn your head to the right',
        alignmentScore: 0,
        maxScore: 0,
        isFaceNear: true,
        isFaceStraight: true,
        eyeDistanceNormalized: 0,
        eyeAngleDeg: rollDeg,
      );
    }
    return FaceGuidance(
      isInsideFrame: false,
      statusColor: 'red',
      message: 'Turn your head to the right',
      alignmentScore: 0,
      maxScore: 0,
      isFaceNear: true,
      isFaceStraight: true,
      eyeDistanceNormalized: 0,
      eyeAngleDeg: rollDeg,
    );
  }

  // targetPose == CapturePose.right
  if (isRightProfile) {
    return FaceGuidance(
      isInsideFrame: true,
      statusColor: 'green',
      message: 'Perfect! Hold still.',
      alignmentScore: 0,
      maxScore: 0,
      isFaceNear: true,
      isFaceStraight: true,
      eyeDistanceNormalized: 0,
      eyeAngleDeg: rollDeg,
    );
  }
  if (isFront) {
    return FaceGuidance(
      isInsideFrame: false,
      statusColor: 'yellow',
      message: 'Turn your head to the left',
      alignmentScore: 0,
      maxScore: 0,
      isFaceNear: true,
      isFaceStraight: true,
      eyeDistanceNormalized: 0,
      eyeAngleDeg: rollDeg,
    );
  }
  return FaceGuidance(
    isInsideFrame: false,
    statusColor: 'red',
    message: 'Turn your head to the left',
    alignmentScore: 0,
    maxScore: 0,
    isFaceNear: true,
    isFaceStraight: true,
    eyeDistanceNormalized: 0,
    eyeAngleDeg: rollDeg,
  );
}

FaceCropBox? calculateFaceBoundingBox({
  required List<double> normalizedBbox, // [minX, minY, maxX, maxY]
  required int imageWidth,
  required int imageHeight,
  double padding = 0.25,
}) {
  if (normalizedBbox.length < 4) return null;
  final minX = normalizedBbox[0];
  final minY = normalizedBbox[1];
  final maxX = normalizedBbox[2];
  final maxY = normalizedBbox[3];

  final widthPx = (maxX - minX) * imageWidth;
  final heightPx = (maxY - minY) * imageHeight;
  final centerX = ((minX + maxX) / 2) * imageWidth;
  final centerY = ((minY + maxY) / 2) * imageHeight;

  // React: rawSize = max(width, height) * (1 + padding)
  final rawSize = math.max(widthPx, heightPx) * (1 + padding);
  final sizeLimit = math.min(imageWidth.toDouble(), imageHeight.toDouble());
  final size = math.min(rawSize, sizeLimit).clamp(0.0, sizeLimit);
  if (size <= 0) return null;

  var cropX = centerX - size / 2;
  var cropY = centerY - size / 2;

  cropX = cropX.clamp(0.0, imageWidth.toDouble() - size);
  cropY = cropY.clamp(0.0, imageHeight.toDouble() - size);

  return FaceCropBox(
    x: cropX.round(),
    y: cropY.round(),
    width: size.round(),
    height: size.round(),
  );
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}


