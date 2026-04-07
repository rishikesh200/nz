import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;

import 'package:nyufaz/core/providers/session_provider.dart';
import 'package:nyufaz/features/face_analysis/data/face_analysis_api_client.dart';
import 'package:nyufaz/features/face_analysis/models/face_analysis_result.dart';
import 'package:nyufaz/features/face_analysis/providers/face_analysis_provider.dart';
import 'package:nyufaz/features/face_analysis/widgets/result/result_image_section.dart';

/// Salon / SaaS helpers: align with React [sessionManager.js] + Python backend
/// (`POST /api/session`, `GET /api/session`, `detect-skin` with `session_id`).

/// Ensures a backend skin analysis id (`NYUFAZ_ID_*`) exists and persists it.
/// Matches React `initializeSession` / `createNewSessionWithBackend`.
///
/// Sends `app_session_token` when available so the backend can scope session
/// operations to the correct org/app session (React parity).
Future<String> ensurePersistedSkinAnalysisSession(WidgetRef ref) async {
  final client = ref.read(faceAnalysisApiClientProvider);
  final session = ref.read(sessionProvider);
  final notifier = ref.read(sessionProvider.notifier);
  final backendSid = await client.ensureSkinAnalysisSession(
    storedSessionId: session.skinAnalysisSessionId.trim().isEmpty
        ? null
        : session.skinAnalysisSessionId,
    appSessionToken: session.appSessionToken.trim().isEmpty
        ? null
        : session.appSessionToken.trim(),
    previousSaloonReference: session.previousSaloonReference.trim().isEmpty
        ? null
        : session.previousSaloonReference.trim(),
  );
  if (backendSid != session.skinAnalysisSessionId) {
    notifier.setSkinAnalysisSessionId(backendSid);
  }
  return backendSid;
}

/// If [detect-skin] returns a canonical `skin_reference`, keep local state aligned.
void syncSkinSessionFromDetectResult(WidgetRef ref, FaceAnalysisResult result) {
  final sid = result.sessionId?.trim();
  if (sid == null || sid.isEmpty) return;
  if (!FaceAnalysisApiClient.looksLikeBackendSkinReference(sid)) return;
  final current = ref.read(sessionProvider).skinAnalysisSessionId.trim();
  if (sid != current) {
    ref.read(sessionProvider.notifier).setSkinAnalysisSessionId(sid);
  }
}

/// Clears face scan in-memory state so the next customer never sees the previous scan.
void resetFaceAnalysisFlowState(WidgetRef ref) {
  ref.read(faceAnalysisResultProvider.notifier).clear();
  ref.read(capturedImageForSummaryProvider.notifier).state = null;
  ref.read(sideCapturesForResultProvider.notifier).state = const {};
  ref.read(latestAqiResultProvider.notifier).state = null;
  ref.read(pendingFaceAnalysisProvider.notifier).state = null;
  ResultImageSection.clearMemoryCache();
}

/// New salon customer: clear customer profile, backend skin session id, and face UI state.
void clearSalonCustomerSession(WidgetRef ref) {
  ref.read(sessionProvider.notifier).clearCustomer();
  resetFaceAnalysisFlowState(ref);
}

/// Stylist logout: full session wipe + face flow reset (cart handled separately if needed).
void fullSalonLogout(WidgetRef ref) {
  ref.read(sessionProvider.notifier).logout();
  resetFaceAnalysisFlowState(ref);
}
