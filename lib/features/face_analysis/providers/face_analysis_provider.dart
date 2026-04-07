import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:nyufaz/features/face_analysis/data/face_analysis_api_client.dart';
import 'package:nyufaz/features/face_analysis/models/aqi_result.dart';
import 'package:nyufaz/features/face_analysis/models/face_analysis_result.dart';

final faceAnalysisApiClientProvider = Provider<FaceAnalysisApiClient>((ref) {
  return FaceAnalysisApiClient();
});

/// Holds the last successful face analysis result (marked image, detections, skin score).
/// Cleared when starting a new scan or when app clears session.
final faceAnalysisResultProvider =
    StateNotifierProvider<FaceAnalysisResultNotifier, FaceAnalysisResult?>((
      ref,
    ) {
      return FaceAnalysisResultNotifier();
    });

class FaceAnalysisResultNotifier extends StateNotifier<FaceAnalysisResult?> {
  FaceAnalysisResultNotifier() : super(null);

  void setResult(FaceAnalysisResult result) {
    state = result;
  }

  /// Merges server-stored AI blurbs (e.g. from `/api/get-stored-condition-descriptions`).
  void mergeAiConditionDescriptions(Map<String, String> extra) {
    final s = state;
    if (s == null || extra.isEmpty) return;
    final prev = s.aiConditionDescriptions ?? {};
    if (extra.entries.every((e) => prev[e.key] == e.value)) return;
    final merged = Map<String, String>.from(prev)..addAll(extra);
    if (kDebugMode) {
      debugPrint(
        '[InsightDebug] mergeAiConditionDescriptions +${extra.length} entries '
        'totalKeys=${merged.length} keys=${merged.keys.toList()}',
      );
    }
    state = s.copyWith(aiConditionDescriptions: merged);
  }

  /// Merge/attach a generated mask to an existing skin condition entry.
  /// Non-blocking enrichment: safe to call even if key is missing.
  void mergeSkinConditionMask({
    required String key,
    required String displayName,
    required String maskDataUrl,
  }) {
    final s = state;
    if (s == null) return;
    final sc = s.skinConditions;
    if (sc == null || sc.isEmpty) return;
    final existing = sc[key] ?? sc[displayName];
    if (existing == null) return;
    if (existing.maskDataUrl == maskDataUrl) return;

    final next = Map<String, SkinConditionItem>.from(sc);
    final updated = SkinConditionItem(score: existing.score, maskDataUrl: maskDataUrl);
    if (next.containsKey(key)) next[key] = updated;
    if (next.containsKey(displayName)) next[displayName] = updated;
    state = s.copyWith(skinConditions: next);
  }

  void clear() {
    state = null;
  }
}

/// Original captured image (data URL) sent to the backend — used for summary profile, not the marked/annotated image.
final capturedImageForSummaryProvider = StateProvider<String?>((ref) => null);

/// Side captures (raw) used for React-like left/right result views.
/// Keys: `left`, `right`. Values are `data:image/jpeg;base64,...` data URLs.
final sideCapturesForResultProvider =
    StateProvider<Map<String, String?>>((ref) => const {});

/// Whether the result image displayed in the UI is mirrored.
/// Used to transform *labels only* (e.g. swap left/right cheek text) without
/// changing the underlying detections.
final isDisplayMirroredProvider = StateProvider<bool>((ref) => true);

/// Last AQI payload fetched in result/score flow, reused by Summary screen.
final latestAqiResultProvider = StateProvider<AqiResult?>((ref) => null);

/// Pending analysis: set when user taps Proceed on capture preview. Result screen runs API and shows loader.
class PendingFaceAnalysis {
  const PendingFaceAnalysis({required this.imageDataUrl, required this.age});
  final String imageDataUrl;
  final int age;
}

final pendingFaceAnalysisProvider = StateProvider<PendingFaceAnalysis?>(
  (ref) => null,
);
