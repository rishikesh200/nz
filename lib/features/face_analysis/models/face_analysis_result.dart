import 'package:flutter/foundation.dart';

@immutable
class FacePoint {
  const FacePoint({required this.x, required this.y});

  final double x;
  final double y;

  factory FacePoint.fromJson(Map<String, dynamic> json) {
    final x = json['x'];
    final y = json['y'];
    return FacePoint(
      x: (x is num) ? x.toDouble() : 0.0,
      y: (y is num) ? y.toDouble() : 0.0,
    );
  }
}

@immutable
class FaceShapes {
  const FaceShapes({
    this.chin,
    this.leftCheek,
    this.rightCheek,
    this.nose,
    this.forehead,
  });

  final List<FacePoint>? chin;
  final List<FacePoint>? leftCheek;
  final List<FacePoint>? rightCheek;
  final List<FacePoint>? nose;
  final List<FacePoint>? forehead;

  static List<FacePoint>? _parsePoints(dynamic raw) {
    if (raw is! List) return null;
    final pts =
        raw
            .whereType<Map>()
            .map((e) => FacePoint.fromJson(Map<String, dynamic>.from(e)))
            .toList();
    return pts.length >= 3 ? pts : null;
  }

  factory FaceShapes.fromJson(Map<String, dynamic> json) {
    return FaceShapes(
      chin: _parsePoints(json['chin']),
      leftCheek: _parsePoints(json['left_cheek'] ?? json['leftCheek']),
      rightCheek: _parsePoints(json['right_cheek'] ?? json['rightCheek']),
      nose: _parsePoints(json['nose']),
      forehead: _parsePoints(json['forehead']),
    );
  }
}

/// Result of a single skin detection (YOLO class).
class SkinDetectionItem {
  const SkinDetectionItem({
    required this.classId,
    required this.className,
    required this.confidence,
    this.score,
    this.lowConfidence = false,
    this.uiHidden = false,
    this.region,
    this.matchedRegions,
    this.bbox,
  });

  final int classId;
  final String className;
  final double confidence;
  final double? score;
  final bool lowConfidence;
  /// When true, React saloon skips drawing this detection (`ui_hidden`).
  final bool uiHidden;
  final String? region;
  final List<String>? matchedRegions;
  final List<double>? bbox;

  factory SkinDetectionItem.fromJson(Map<String, dynamic> json) {
    final rawMatched = json['matched_regions'] ?? json['matchedRegions'];
    List<String>? matched;
    if (rawMatched is List) {
      final built = rawMatched
          .where((e) => e != null)
          .map((e) => e.toString())
          .where((s) => s.trim().isNotEmpty)
          .toList();
      if (built.isNotEmpty) matched = built;
    }
    // React normalizeDetection: Dry skin → Oily skin + oily class_id (2).
    var classId = (json['class_id'] ?? json['classId'] ?? 0) as int;
    var className = (json['class_name'] ?? json['className'] ?? '') as String;
    if (className.trim().toLowerCase() == 'dry skin') {
      className = 'Oily skin';
      classId = 2;
    }
    return SkinDetectionItem(
      classId: classId,
      className: className,
      confidence: ((json['confidence'] ?? 0) as num).toDouble(),
      score: json['score'] != null ? ((json['score'] as num).toDouble()) : null,
      lowConfidence: json['low_confidence'] == true,
      uiHidden: json['ui_hidden'] == true,
      region: (json['region'] is String) ? (json['region'] as String) : null,
      matchedRegions: matched,
      bbox: json['bbox'] != null
          ? List<double>.from((json['bbox'] as List).map((e) => (e as num).toDouble()))
          : null,
    );
  }
}

/// Skin score from backend (final_skin_score, grade, skin_label_scores for radar).
class SkinScoreResult {
  const SkinScoreResult({
    required this.finalSkinScore,
    this.grade,
    this.skinLabelScores,
  });

  final double finalSkinScore;
  final String? grade;
  /// Per-condition/label scores 0–100 for radar and concerns (e.g. Hydration, Oxygen, Acne).
  final Map<String, double>? skinLabelScores;

  factory SkinScoreResult.fromJson(Map<String, dynamic> json) {
    final score = json['final_skin_score'] ?? json['finalSkinScore'] ?? json['score'];
    final numScore = (score is num) ? score.toDouble() : 0.0;
    Map<String, double>? labelScores;
    final raw = json['skin_label_scores'];
    if (raw is Map<String, dynamic>) {
      labelScores = raw.map((k, v) => MapEntry(k, (v is num) ? v.toDouble() : 0.0));
    }
    if (labelScores == null || labelScores.isEmpty) {
      final condRaw = json['condition_scores'];
      if (condRaw is Map<String, dynamic>) {
        labelScores = condRaw.map((k, v) => MapEntry(k, (v is num) ? v.toDouble() : 0.0));
      }
    }
    return SkinScoreResult(
      finalSkinScore: numScore,
      grade: json['grade'] as String?,
      skinLabelScores: labelScores,
    );
  }
}

/// One skin condition from backend (hydration, oxygen, etc.) with score and optional mask data URL.
class SkinConditionItem {
  const SkinConditionItem({required this.score, this.maskDataUrl});

  final double score;
  final String? maskDataUrl;

  factory SkinConditionItem.fromJson(Map<String, dynamic> json) {
    final s = json['score'];
    final score = (s is num) ? s.toDouble() : 0.0;
    final mask = json['mask'] ?? json['mask_url'] ?? json['mask_data_url'] ?? json['image'];
    String? maskUrl;
    if (mask is String) maskUrl = mask;
    return SkinConditionItem(score: score, maskDataUrl: maskUrl);
  }
}

/// Full face/skin analysis result from detect-skin API.
class FaceAnalysisResult {
  const FaceAnalysisResult({
    required this.sessionId,
    required this.markedImageDataUrl,
    required this.detections,
    this.skinScore,
    this.skinConditions,
    this.totalDetections = 0,
    this.aiConditionDescriptions,
    this.aiConditionDescriptionsPending = false,
    this.frontMarkedImageDataUrl,
    this.sideMarkedImageDataUrls,
    this.frontDetections,
    this.sideDetectionsByKey,
    this.faceShapes,
    this.sideFaceShapesByKey,
  });

  final String? sessionId;
  final String markedImageDataUrl;
  final List<SkinDetectionItem> detections;
  final SkinScoreResult? skinScore;
  /// Key: e.g. hydration, oxygen. Value: score + optional mask data URL.
  final Map<String, SkinConditionItem>? skinConditions;
  final int totalDetections;
  /// Per-condition AI blurbs when backend returns `ai_condition_descriptions`.
  final Map<String, String>? aiConditionDescriptions;
  /// Backend indicates descriptions are still being generated.
  final bool aiConditionDescriptionsPending;

  /// Front (primary) marked image returned by the first detect-skin call.
  /// When null, UI should fall back to [markedImageDataUrl].
  final String? frontMarkedImageDataUrl;

  /// Side marked images returned by detect-skin calls for left/right.
  /// Keys: `left`, `right`.
  final Map<String, String?>? sideMarkedImageDataUrls;

  /// Front detections returned by the first detect-skin call.
  final List<SkinDetectionItem>? frontDetections;

  /// Side detections keyed by `left`/`right`.
  final Map<String, List<SkinDetectionItem>>? sideDetectionsByKey;

  /// Backend face-region guide shapes for the front view (pipeline.face_shapes).
  final FaceShapes? faceShapes;

  /// Side-view face-region shapes keyed by `left`/`right` (side_results[*].pipeline.face_shapes).
  final Map<String, FaceShapes>? sideFaceShapesByKey;

  FaceAnalysisResult copyWith({
    String? sessionId,
    String? markedImageDataUrl,
    List<SkinDetectionItem>? detections,
    SkinScoreResult? skinScore,
    Map<String, SkinConditionItem>? skinConditions,
    int? totalDetections,
    Map<String, String>? aiConditionDescriptions,
    bool? aiConditionDescriptionsPending,
    String? frontMarkedImageDataUrl,
    Map<String, String?>? sideMarkedImageDataUrls,
    List<SkinDetectionItem>? frontDetections,
    Map<String, List<SkinDetectionItem>>? sideDetectionsByKey,
    FaceShapes? faceShapes,
    Map<String, FaceShapes>? sideFaceShapesByKey,
  }) {
    return FaceAnalysisResult(
      sessionId: sessionId ?? this.sessionId,
      markedImageDataUrl: markedImageDataUrl ?? this.markedImageDataUrl,
      detections: detections ?? this.detections,
      skinScore: skinScore ?? this.skinScore,
      skinConditions: skinConditions ?? this.skinConditions,
      totalDetections: totalDetections ?? this.totalDetections,
      aiConditionDescriptions:
          aiConditionDescriptions ?? this.aiConditionDescriptions,
      aiConditionDescriptionsPending: aiConditionDescriptionsPending ??
          this.aiConditionDescriptionsPending,
      frontMarkedImageDataUrl:
          frontMarkedImageDataUrl ?? this.frontMarkedImageDataUrl,
      sideMarkedImageDataUrls:
          sideMarkedImageDataUrls ?? this.sideMarkedImageDataUrls,
      frontDetections: frontDetections ?? this.frontDetections,
      sideDetectionsByKey:
          sideDetectionsByKey ?? this.sideDetectionsByKey,
      faceShapes: faceShapes ?? this.faceShapes,
      sideFaceShapesByKey: sideFaceShapesByKey ?? this.sideFaceShapesByKey,
    );
  }

  factory FaceAnalysisResult.fromJson(Map<String, dynamic> json) {
    final detectionsList = json['detections'] as List<dynamic>? ?? [];
    Map<String, SkinConditionItem>? conditions;
    final rawCond = json['skin_conditions'];
    if (rawCond is Map<String, dynamic>) {
      conditions = rawCond.map((k, v) {
        if (v is Map<String, dynamic>) {
          return MapEntry(k, SkinConditionItem.fromJson(v));
        }
        return MapEntry(k, const SkinConditionItem(score: 0));
      });
    }
    Map<String, String>? aiDesc;
    final rawAi = json['ai_condition_descriptions'];
    if (rawAi is Map) {
      final built = <String, String>{};
      rawAi.forEach((k, v) {
        built[k.toString()] = v is String ? v : '$v';
      });
      aiDesc = built.isEmpty ? null : built;
    }
    if (kDebugMode) {
      if (aiDesc == null) {
        debugPrint(
          '[FaceAnalysisResult] ai_condition_descriptions: absent or not a Map '
          '(type=${rawAi?.runtimeType})',
        );
      } else {
        debugPrint(
          '[FaceAnalysisResult] ai_condition_descriptions: ${aiDesc.length} keys '
          '${aiDesc.keys.toList()}',
        );
      }
    }
    final rawFront = json['front_detections'] as List<dynamic>?;
    final frontDetections = rawFront
        ?.map((e) => SkinDetectionItem.fromJson(e as Map<String, dynamic>))
        .toList();

    final sideResults = json['side_results'];
    Map<String, List<SkinDetectionItem>>? sideDetectionsByKey;
    Map<String, String?>? sideMarkedImageDataUrls;
    Map<String, FaceShapes>? sideFaceShapesByKey;
    if (sideResults is List) {
      sideDetectionsByKey = {};
      sideMarkedImageDataUrls = {};
      sideFaceShapesByKey = {};
      for (final rawSr in sideResults) {
        if (rawSr is! Map) continue;
        final key = rawSr['key'] as String?;
        if (key == null) continue;
        final dets = (rawSr['detections'] as List<dynamic>? ?? [])
            .map((e) => SkinDetectionItem.fromJson(e as Map<String, dynamic>))
            .toList();
        sideDetectionsByKey[key] = dets;
        sideMarkedImageDataUrls[key] = rawSr['marked_image'] as String?;

        // side_results[*].pipeline.face_shapes
        final pipeline = rawSr['pipeline'];
        if (pipeline is Map) {
          final fs = pipeline['face_shapes'];
          if (fs is Map) {
            sideFaceShapesByKey[key] =
                FaceShapes.fromJson(Map<String, dynamic>.from(fs));
          }
        } else {
          // fallback: sometimes face_shapes is attached at top-level of side result
          final fs = rawSr['face_shapes'];
          if (fs is Map) {
            sideFaceShapesByKey[key] =
                FaceShapes.fromJson(Map<String, dynamic>.from(fs));
          }
        }
      }
    }

    // Front pipeline.face_shapes
    FaceShapes? faceShapes;
    final pipeline = json['pipeline'];
    if (pipeline is Map) {
      final fs = pipeline['face_shapes'];
      if (fs is Map) {
        faceShapes = FaceShapes.fromJson(Map<String, dynamic>.from(fs));
      }
    } else {
      final fs = json['face_shapes'];
      if (fs is Map) {
        faceShapes = FaceShapes.fromJson(Map<String, dynamic>.from(fs));
      }
    }

    return FaceAnalysisResult(
      sessionId: json['session_id'] as String?,
      markedImageDataUrl: (json['marked_image'] ?? '') as String,
      detections: detectionsList
          .map((e) => SkinDetectionItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      skinScore: json['skin_score'] != null
          ? SkinScoreResult.fromJson(json['skin_score'] as Map<String, dynamic>)
          : null,
      skinConditions: conditions,
      totalDetections: (json['total_detections'] as int?) ?? 0,
      aiConditionDescriptions: aiDesc,
      aiConditionDescriptionsPending:
          json['ai_condition_descriptions_pending'] == true,
      frontMarkedImageDataUrl: json['front_marked_image'] as String?,
      frontDetections: frontDetections,
      sideDetectionsByKey: sideDetectionsByKey,
      sideMarkedImageDataUrls: sideMarkedImageDataUrls,
      faceShapes: faceShapes,
      sideFaceShapesByKey:
          (sideFaceShapesByKey != null && sideFaceShapesByKey.isNotEmpty)
              ? sideFaceShapesByKey
              : null,
    );
  }
}
