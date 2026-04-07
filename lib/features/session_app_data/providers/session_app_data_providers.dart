import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';

import 'package:nyufaz/core/providers/session_provider.dart';
import 'package:nyufaz/core/services/local_storage_service.dart';
import 'package:nyufaz/features/session_app_data/data/session_app_data_api_client.dart';
import 'package:nyufaz/features/session_app_data/models/page_setup_page_background.dart';
import 'package:nyufaz/features/session_app_data/models/skin_analysis_plan_flags.dart';
import 'package:nyufaz/features/session_app_data/models/session_app_data_models.dart';

final sessionAppDataApiClientProvider = Provider<SessionAppDataApiClient>((ref) {
  return SessionAppDataApiClient();
});

/// `page-setup` with SharedPreferences cache (React `sessionStorage` parity).
///
/// Returns cached JSON immediately when it matches the current token, then
/// refreshes in the background and invalidates if the payload changed.
final pageSetupProvider =
    AsyncNotifierProvider<PageSetupNotifier, SessionPageSetup?>(
  PageSetupNotifier.new,
);

class PageSetupNotifier extends AsyncNotifier<SessionPageSetup?> {
  @override
  Future<SessionPageSetup?> build() async {
    final token = ref.watch(sessionProvider.select((s) => s.appSessionToken.trim()));
    if (token.isEmpty) return null;

    final storage = ref.read(localStorageServiceProvider);
    final cachedMap = storage.readPageSetupJsonForToken(token);
    SessionPageSetup? cached;
    if (cachedMap != null) {
      try {
        cached = SessionPageSetup.fromJson(cachedMap);
      } catch (_) {
        await storage.clearPageSetupCache();
      }
    }

    if (cached != null) {
      unawaited(_refreshInBackground(token));
      return cached;
    }

    final client = ref.read(sessionAppDataApiClientProvider);
    final map = await client.fetchPageSetupMap(token);
    if (map != null) {
      await storage.writePageSetupCache(token, map);
      return SessionPageSetup.fromJson(map);
    }
    return null;
  }

  Future<void> _refreshInBackground(String token) async {
    final client = ref.read(sessionAppDataApiClientProvider);
    Map<String, dynamic>? map;
    try {
      map = await client.fetchPageSetupMap(token);
    } catch (_) {
      return;
    }
    if (map == null) return;

    final storage = ref.read(localStorageServiceProvider);
    final prevJson = storage.pageSetupCachedPayloadJsonForToken(token);
    final nextJson = jsonEncode(map);
    if (prevJson != null && prevJson == nextJson) return;

    await storage.writePageSetupCache(token, map);

    try {
      final current = ref.read(sessionProvider).appSessionToken.trim();
      if (current != token) return;
      ref.invalidate(pageSetupProvider);
    } catch (_) {
      // Ref / provider tree may be torn down.
    }
  }
}

/// Conic sweep for [ConicHalfBackground]: admin primary/secondary with brand defaults.
final pageSetupConicSweepProvider = Provider<SweepGradient>((ref) {
  final setup = ref.watch(pageSetupProvider).valueOrNull;
  return PageSetupPageBackground.sweepFromExternalFields(
    setup?.externalFields ?? const {},
  );
});

final landingPageProvider = FutureProvider<SessionLandingPage?>((ref) async {
  final token = ref.watch(sessionProvider).appSessionToken.trim();
  if (token.isEmpty) return null;
  final client = ref.watch(sessionAppDataApiClientProvider);
  return client.fetchLandingPage(token);
});

final questionnaireProvider =
    FutureProvider<List<SessionQuestionnaireQuestion>?>((ref) async {
  final token = ref.watch(sessionProvider).appSessionToken.trim();
  if (token.isEmpty) return null;
  final client = ref.watch(sessionAppDataApiClientProvider);
  return client.fetchQuestionnaire(token);
});

final segmentationProvider = FutureProvider<SessionSegmentation?>((ref) async {
  final token = ref.watch(sessionProvider).appSessionToken.trim();
  if (token.isEmpty) return null;
  final client = ref.watch(sessionAppDataApiClientProvider);
  return client.fetchSegmentation(token);
});

/// Convenience provider: computed allowed condition set.
/// Returns `null` to mean "no restrictions / show all".
final allowedConditionsProvider = FutureProvider<Set<String>?>((ref) async {
  final seg = await ref.watch(segmentationProvider.future);
  if (seg == null) return null; // match React: null means "show all"
  final allowed = seg.allowedOptions;
  // If backend returns segmentation but there are no "yes" fields, treat it as
  // unrestricted. This avoids hiding all concerns unintentionally.
  final out = allowed.isEmpty ? null : allowed;
  if (kDebugMode) {
    debugPrint(
      '[Segmentation] allowedConditions ${out == null ? "null(show all)" : "count=${out.length} keys=${out.take(12).toList()}"}',
    );
  }
  return out;
});

final skinGoalConfigProvider = FutureProvider<SessionSkinGoalConfig?>((ref) async {
  final token = ref.watch(sessionProvider).appSessionToken.trim();
  if (token.isEmpty) return null;
  final client = ref.watch(sessionAppDataApiClientProvider);
  return client.fetchSkinGoal(token);
});

final skinAnalysisPlanFlagsProvider = FutureProvider<SkinAnalysisPlanFlags>((ref) async {
  final setup = await ref.watch(pageSetupProvider.future);
  return SkinAnalysisPlanFlags.fromPlan(setup?.plan);
});

/// Saloon `GET .../summary`: AI summary visibility + PDF + `generate-routine` flag.
final summaryAppDataProvider = FutureProvider<SessionSummaryAppData>((ref) async {
  final token =
      ref.watch(sessionProvider.select((s) => s.appSessionToken.trim()));
  final client = ref.read(sessionAppDataApiClientProvider);
  return client.fetchSummaryAppData(token);
});

final suggestProductConfigProvider =
    FutureProvider<SessionSuggestProductConfig?>((ref) async {
  final token = ref.watch(sessionProvider).appSessionToken.trim();
  if (token.isEmpty) return null;
  final client = ref.watch(sessionAppDataApiClientProvider);
  return client.fetchSuggestProductConfig(token);
});

/// Saloon `GET .../capture`: notice text shown in the disclaimer step.
final captureAppDataProvider =
    FutureProvider.family<SessionCaptureAppData?, String>((ref, token) async {
  final t = token.trim();
  if (t.isEmpty) return null;
  final client = ref.watch(sessionAppDataApiClientProvider);
  return client.fetchCapture(t);
});

/// Warmup provider to prefetch all app-data endpoints in background.
///
/// This should be read using `ref.read(sessionAppDataWarmupProvider);` and never
/// awaited by UI interactions. It intentionally starts requests in parallel.
final sessionAppDataWarmupProvider = Provider<void>((ref) {
  ref.read(pageSetupProvider);
  ref.read(pageSetupConicSweepProvider);
  ref.read(landingPageProvider);
  ref.read(questionnaireProvider);
  ref.read(segmentationProvider);
  ref.read(skinGoalConfigProvider);
  ref.read(skinAnalysisPlanFlagsProvider);
  ref.read(summaryAppDataProvider);
  ref.read(suggestProductConfigProvider);

  final token = ref.read(sessionProvider).appSessionToken.trim();
  if (token.isNotEmpty) {
    ref.read(captureAppDataProvider(token));
  }
});

