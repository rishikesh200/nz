import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'dart:async';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import 'package:nyufaz/core/layout/app_layout.dart';
import 'package:nyufaz/core/config/app_config.dart';
import 'package:nyufaz/core/providers/session_provider.dart';
import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/core/widgets/common/app_gradient_button.dart';
import 'package:nyufaz/core/widgets/common/app_page_scaffold.dart';
import 'package:nyufaz/core/widgets/common/glass_surface.dart';
import 'package:nyufaz/core/widgets/common/glass_skeleton.dart';
import 'package:nyufaz/features/face_analysis/config/skin_condition_config.dart';
import 'package:nyufaz/features/face_analysis/data/face_analysis_api_client.dart';
import 'package:nyufaz/features/face_analysis/models/face_analysis_result.dart';
import 'package:nyufaz/features/face_analysis/providers/face_analysis_provider.dart';
import 'package:nyufaz/features/face_analysis/services/skin_analysis_session_flow.dart';
import 'package:nyufaz/features/face_analysis/widgets/concern_chip_old.dart';
import 'package:nyufaz/features/face_analysis/widgets/result/result_image_section.dart';
import 'package:nyufaz/features/face_analysis/widgets/result/skin_score_card.dart';
import 'package:nyufaz/features/face_analysis/widgets/skin_concern_chip.dart';
import 'package:nyufaz/features/face_analysis/widgets/skin_radar_chart.dart';
import 'package:nyufaz/features/session_app_data/models/session_app_data_models.dart';
import 'package:nyufaz/features/session_app_data/models/skin_analysis_plan_flags.dart';
import 'package:nyufaz/features/session_app_data/providers/session_app_data_providers.dart';

final Set<String> _insightNarrativeDebugOnce = <String>{};

/// Full skin analysis results with polished entry + interaction animations:
///
/// Animations added vs original:
/// 1. **Page entry** – title, image, tabs, and content each slide up + fade in
///    with staggered delays using [_FadeSlideIn].
/// 2. **Tab switch** – content area uses [AnimatedSwitcher] with a custom
///    slide+fade transition so switching Overview/Concerns/Score feels fluid.
/// 3. **Concern chip grid** – chips stagger in with [_StaggeredChips] when the
///    Concerns tab mounts.
/// 4. **Condition detail panel** – slides down from above when a concern is
///    selected, using [AnimatedSize] + [AnimatedSwitcher].
/// 5. **Before/After sub-tab bar** – AnimatedSwitcher crossfade.
class FaceAnalysisResultScreen extends ConsumerStatefulWidget {
  const FaceAnalysisResultScreen({super.key});

  @override
  ConsumerState<FaceAnalysisResultScreen> createState() =>
      _FaceAnalysisResultScreenState();
}

class _FaceAnalysisResultScreenState
    extends ConsumerState<FaceAnalysisResultScreen>
    with TickerProviderStateMixin {
  String? _selectedCondition;
  String _imageView = 'front'; // 'front' | 'left' | 'right'
  String? _analysisError;
  bool _pendingHandled = false;
  String? _prewarmedSessionId;
  // Default to "Concerns" tab on first open.
  // Tab order: Concerns (0), Overview (1), Score (2)
  int _tabIndex = 0;
  String? _descriptionPollSessionId;
  String? _previousFetchSessionId;
  bool _previousLoading = false;
  int _overviewRadarSubTab = 1;
  PreviousSkinAnalysisResult? _previousAnalysis;
  bool _continueNavigating = false;

  // ── Entry animation controller ──────────────────────────────────────────
  late final AnimationController _entryCtrl;
  bool _isDisposed = false;
  int _prewarmGeneration = 0;

  @override
  void initState() {
    super.initState();
    _entryCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _prewarmGeneration++;
    _entryCtrl.dispose();
    super.dispose();
  }

  /// Saloon [SkinResultsPage.jsx]: plan default until segmentation loads; then
  /// `Advanced graphical charts` / `Radar Chart` rows override when present.
  bool _showOverviewRadarTab(
    SkinAnalysisPlanFlags planFlags,
    AsyncValue<SessionSegmentation?> segmentationAsync,
  ) {
    if (segmentationAsync.isLoading) {
      return planFlags.enableRadarChart;
    }
    final seg = segmentationAsync.valueOrNull;
    if (seg == null) {
      return planFlags.enableRadarChart;
    }
    final fromSeg = seg.radarChartEnabledFromSegmentation;
    return fromSeg ?? planFlags.enableRadarChart;
  }

  /// Saloon [SkinResultsPage.handleContinue]: results → skin-goals, or skip to
  /// skin-routine (`/summary`) when `skin-goal` has no `selected_fields`.
  Future<void> _continueAfterResults() async {
    if (_continueNavigating) return;
    setState(() => _continueNavigating = true);
    try {
      final token = ref.read(sessionProvider).appSessionToken.trim();
      if (token.isEmpty) {
        if (mounted) context.push('/skin-goals');
        return;
      }
      try {
        final cfg = await ref.read(skinGoalConfigProvider.future);
        if (cfg == null) {
          if (mounted) context.push('/skin-goals');
          return;
        }
        if (cfg.isEmpty) {
          ref.read(sessionProvider.notifier).updateSkinGoals(const <String>[]);
          if (mounted) context.push('/summary');
          return;
        }
        if (mounted) context.push('/skin-goals');
      } catch (_) {
        if (mounted) context.push('/skin-goals');
      }
    } finally {
      if (mounted) setState(() => _continueNavigating = false);
    }
  }

  Future<void> _waitTwoFrames() async {
    // Ensure the first result frame paints before any "extra" work begins.
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
  }

  void _scheduleIdlePrewarmMasks(
    FaceAnalysisResult result, {
    required String sessionId,
  }) {
    _prewarmGeneration++;
    final int gen = _prewarmGeneration;

    bool isCancelled() =>
        _isDisposed ||
        !mounted ||
        gen != _prewarmGeneration ||
        _prewarmedSessionId != sessionId;

    // Schedule as idle-priority work so animations/taps win.
    SchedulerBinding.instance.scheduleTask<void>(() async {
      if (isCancelled()) return;

      await _waitTwoFrames();
      if (isCancelled()) return;

      // Chunk in tiny batches so we never monopolize the UI isolate.
      await ResultImageSection.prewarmPipelineMasksChunked(
        result,
        isCancelled: isCancelled,
        batchSize: 1,
        gap: const Duration(milliseconds: 16),
      );
    }, Priority.idle);
  }

  // ── Analysis logic (unchanged) ──────────────────────────────────────────

  Future<void> _runPendingAnalysis(PendingFaceAnalysis pending) async {
    try {
      final client = ref.read(faceAnalysisApiClientProvider);
      final session = ref.read(sessionProvider);
      final planFlags = await ref.read(skinAnalysisPlanFlagsProvider.future);
      final appSessionToken = session.appSessionToken.trim();
      final skinType = session.customerSkinType.trim();
      final backendSid = await ensurePersistedSkinAnalysisSession(ref);
      final allowedSet = await ref.read(allowedConditionsProvider.future);
      final result = await client.detectSkin(
        imageDataUrl: pending.imageDataUrl,
        age: pending.age,
        sessionId: backendSid,
        appSessionToken: appSessionToken.isEmpty ? null : appSessionToken,
        skinType: skinType.isEmpty ? null : skinType,
        allowedConditions: allowedSet == null ? null : allowedSet.toList(),
        useOllamaForDescriptions: planFlags.enableOllamaDescriptions,
      );
      syncSkinSessionFromDetectResult(ref, result);
      final sessionNow = ref.read(sessionProvider);
      final saveOk = await client.saveAnalysis(
        sessionId: result.sessionId ?? backendSid,
        faceResult: result,
        name: sessionNow.customerName,
        mobileNumber: sessionNow.customerPhone,
        email: sessionNow.customerEmail,
        gender: sessionNow.customerGender,
        skinType: sessionNow.customerSkinType,
        age: int.tryParse(sessionNow.customerAge.trim()),
        appSessionToken: sessionNow.appSessionToken.trim().isEmpty
            ? null
            : sessionNow.appSessionToken.trim(),
      );
      if (kDebugMode)
        print('[FaceAnalysisResult] save: ${saveOk ? "ok" : "failed"}');
      if (!mounted) return;
      ref.read(faceAnalysisResultProvider.notifier).setResult(result);

      // Non-blocking React parity: kick off background enrichment (AI descriptions + masks).
      unawaited(_kickoffNonBlockingEnrichment(result));
    } on FaceAnalysisException catch (e) {
      if (!mounted) return;
      setState(() => _analysisError = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _analysisError = 'Analysis failed. Please try again.');
    } finally {
      if (mounted) ref.read(pendingFaceAnalysisProvider.notifier).state = null;
    }
  }

  Future<void> _kickoffNonBlockingEnrichment(FaceAnalysisResult result) async {
    try {
      final session = ref.read(sessionProvider);
      final planFlags = await ref.read(skinAnalysisPlanFlagsProvider.future);
      if (!planFlags.enableOllamaDescriptions) return;

      final sid = (result.sessionId ?? session.skinAnalysisSessionId).trim();
      if (sid.isEmpty) return;

      final existing =
          result.aiConditionDescriptions ?? const <String, String>{};
      final shouldGenerate =
          result.aiConditionDescriptionsPending || existing.isEmpty;
      if (!shouldGenerate) return;

      final requested = <String>{};
      for (final d in result.detections) {
        final name = d.className.trim();
        if (name.isEmpty) continue;
        if (name == 'Unknown' || name == 'Mole') continue;
        if (existing.containsKey(name)) continue;
        requested.add(name);
        if (requested.length >= 12) break;
      }

      // Core concerns when they need attention.
      const threshold = 75.0;
      final sc = result.skinConditions ?? const <String, SkinConditionItem>{};
      void addIfNeedsAttention(String displayName, String key) {
        final entry = sc[key] ?? sc[displayName];
        final score = entry?.score ?? 100;
        if (score < threshold && !existing.containsKey(displayName)) {
          requested.add(displayName);
        }
      }

      addIfNeedsAttention('Hydration', 'hydration');
      addIfNeedsAttention('Oxygen', 'oxygen');
      addIfNeedsAttention('Smoothness', 'smoothness');
      addIfNeedsAttention('Dullness', 'dullness');
      addIfNeedsAttention('Uneven Skintone', 'uneven_skintone');

      if (requested.isEmpty) return;

      final payload = <String, dynamic>{
        'detections': [
          for (final d in result.detections)
            {
              'class_name': d.className,
              'class_id': d.classId,
              'confidence': d.confidence,
              'score': d.score,
              'low_confidence': d.lowConfidence,
              if (d.bbox != null) 'bbox': d.bbox,
            },
        ],
        'skin_score': result.skinScore != null
            ? {
                'final_skin_score': result.skinScore!.finalSkinScore,
                'grade': result.skinScore!.grade,
                'skin_label_scores': result.skinScore!.skinLabelScores,
              }
            : null,
        'skin_conditions': result.skinConditions?.map(
          (k, v) => MapEntry(k, {
            'score': v.score,
            if (v.maskDataUrl != null) 'mask': v.maskDataUrl,
          }),
        ),
        'user_data': <String, dynamic>{
          if (session.customerName.isNotEmpty) 'name': session.customerName,
          if (session.customerGender.isNotEmpty)
            'gender': session.customerGender,
          if (session.customerSkinType.isNotEmpty)
            'skin_type': session.customerSkinType,
          if (session.customerAge.isNotEmpty)
            'age': int.tryParse(session.customerAge.trim()),
        },
        'aqi_data': null,
        'session_id': sid,
        if (session.appSessionToken.trim().isNotEmpty)
          'app_session_token': session.appSessionToken.trim(),
        'use_ollama_for_descriptions': true,
        'requested_conditions': requested.toList(),
      };

      final client = ref.read(faceAnalysisApiClientProvider);
      final desc = await client.generateConditionDescriptions(payload: payload);
      if (!mounted || _isDisposed) return;
      if (desc.isNotEmpty) {
        ref
            .read(faceAnalysisResultProvider.notifier)
            .mergeAiConditionDescriptions(desc);
      }

      // Masks: only request core ones if missing.
      final token = session.appSessionToken.trim();
      final needsMaskKeys = <String, String>{
        'hydration': 'Hydration',
        'oxygen': 'Oxygen',
        'smoothness': 'Smoothness',
        'dullness': 'Dullness',
        'uneven_skintone': 'Uneven Skintone',
      };
      for (final entry in needsMaskKeys.entries) {
        if (!mounted || _isDisposed) return;
        final key = entry.key;
        final display = entry.value;
        final c =
            result.skinConditions?[key] ?? result.skinConditions?[display];
        if (c?.maskDataUrl != null) continue;
        final mask = await client.generateSkinConditionMask(
          sessionId: sid,
          condition: display,
          appSessionToken: token.isEmpty ? null : token,
        );
        if (mask == null || mask.isEmpty) continue;
        try {
          ref
              .read(faceAnalysisResultProvider.notifier)
              .mergeSkinConditionMask(
                key: key,
                displayName: display,
                maskDataUrl: mask,
              );
        } catch (_) {
          // ignore
        }
      }
    } catch (_) {
      // ignore: never block UX
    }
  }

  Future<void> _pollStoredDescriptionsIfNeeded({
    required String sessionId,
  }) async {
    final client = ref.read(faceAnalysisApiClientProvider);
    final appSessionToken = ref.read(sessionProvider).appSessionToken.trim();
    for (var attempt = 0; attempt < 12; attempt++) {
      if (!mounted || _isDisposed) return;
      if (attempt >= 1) {
        final delayMs = attempt <= 3
            ? 1200
            : attempt <= 6
            ? 2000
            : 3000;
        await Future<void>.delayed(Duration(milliseconds: delayMs));
        if (!mounted || _isDisposed) return;
      }
      FaceAnalysisResult? current;
      try {
        current = ref.read(faceAnalysisResultProvider);
      } catch (_) {
        return;
      }
      if (current?.sessionId != sessionId) return;

      try {
        final fetch = await client.fetchStoredConditionDescriptions(
          sessionId: sessionId,
          appSessionToken: appSessionToken.isEmpty ? null : appSessionToken,
        );
        if (!mounted || _isDisposed) return;
        final map = fetch.descriptions;
        if (map.isNotEmpty) {
          try {
            ref
                .read(faceAnalysisResultProvider.notifier)
                .mergeAiConditionDescriptions(map);
          } catch (_) {
            return;
          }
        }
        if (fetch.abortPolling) break;
      } catch (_) {
        // ignore and keep retrying with backoff
      }
    }
  }

  Future<void> _loadPreviousAnalysisIfNeeded({
    required String sessionId,
  }) async {
    if (_previousFetchSessionId == sessionId || _previousLoading) return;
    setState(() {
      _previousFetchSessionId = sessionId;
      _previousLoading = true;
      _previousAnalysis = null;
    });
    final client = ref.read(faceAnalysisApiClientProvider);
    final appSessionToken = ref.read(sessionProvider).appSessionToken.trim();
    final previous = await client.fetchPreviousSkinAnalysis(
      sessionId: sessionId,
      appSessionToken: appSessionToken.isEmpty ? null : appSessionToken,
    );
    if (!mounted) return;
    setState(() {
      _previousAnalysis = previous;
      _previousLoading = false;
      if (previous == null || !previous.hasData) _overviewRadarSubTab = 1;
    });
  }

  // ── Build ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final result = ref.watch(faceAnalysisResultProvider);
    final pending = ref.watch(pendingFaceAnalysisProvider);
    final planFlagsAsync = ref.watch(skinAnalysisPlanFlagsProvider);
    final planFlags =
        planFlagsAsync.valueOrNull ?? SkinAnalysisPlanFlags.fromPlan(null);
    final segmentationAsync = ref.watch(segmentationProvider);
    final showOverviewTab = _showOverviewRadarTab(planFlags, segmentationAsync);
    final scoreTabIndex = showOverviewTab ? 2 : 1;

    // Keep current selection valid when Overview is disabled.
    if (!showOverviewTab && _tabIndex == 1) _tabIndex = 0;
    if (!showOverviewTab && _tabIndex > scoreTabIndex)
      _tabIndex = scoreTabIndex;

    // ── Null / loading / error states ─────────────────────────────────
    if (result == null) {
      final showLoader =
          _analysisError == null && (pending != null || _pendingHandled);
      if (pending != null && !_pendingHandled) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_pendingHandled && mounted) {
            setState(() => _pendingHandled = true);
            _runPendingAnalysis(pending);
          }
        });
      }
      if (showLoader) {
        return AppPageScaffold(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Analyzing Your Skin',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: 24.h),
                const CircularProgressIndicator(color: AppColors.textSecondary),
                SizedBox(height: 16.h),
                Text(
                  'Please wait…',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        );
      }
      if (_analysisError != null) {
        return AppPageScaffold(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _analysisError!,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textPrimary,
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 16.h),
                AppGradientButton(
                  label: 'Back to Scan',
                  onPressed: () => context.go('/face-scan'),
                  minHeight: 48,
                  borderRadius: 12.r,
                  padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                  fontSize: Theme.of(context).textTheme.labelLarge?.fontSize,
                  widthMode: AppGradientButtonWidth.fit,
                ),
              ],
            ),
          ),
        );
      }
      return AppPageScaffold(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'No analysis result',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(color: AppColors.textPrimary),
              ),
              SizedBox(height: 16.h),
              AppGradientButton(
                label: 'Back to Scan',
                onPressed: () => context.go('/face-scan'),
                minHeight: 48,
                borderRadius: 12.r,
                padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                fontSize: Theme.of(context).textTheme.labelLarge?.fontSize,
                widthMode: AppGradientButtonWidth.fit,
              ),
            ],
          ),
        ),
      );
    }

    // ── Side-effects on result ────────────────────────────────────────
    final sessionId = result.sessionId ?? 'no-session';
    if (_prewarmedSessionId != sessionId) {
      _prewarmedSessionId = sessionId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // Idle-priority + chunked: never let this compete with first paint or taps.
        try {
          _scheduleIdlePrewarmMasks(result, sessionId: sessionId);
        } catch (e) {
          if (kDebugMode) {
            debugPrint('[ResultImageSection] idle prewarm schedule failed: $e');
          }
        }
      });
    }
    final sid = result.sessionId;
    if (sid != null && sid.isNotEmpty && _descriptionPollSessionId != sid) {
      _descriptionPollSessionId = sid;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _pollStoredDescriptionsIfNeeded(sessionId: sid);
      });
    }
    if (sid != null && sid.isNotEmpty && _previousFetchSessionId != sid) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _loadPreviousAnalysisIfNeeded(sessionId: sid);
      });
    }

    // React parity: drive both Overview + Concerns from one unified item list.
    // This prevents "Overview shows more than Concerns" mismatches.
    final token = ref.watch(sessionProvider).appSessionToken.trim();
    final allowedAsync = ref.watch(allowedConditionsProvider);
    final waitForSegmentation = token.isNotEmpty && allowedAsync.isLoading;

    final baseConcernItems = buildConcernItems(result);
    final allowedSet = allowedAsync.valueOrNull;
    final concernItems = waitForSegmentation
        ? const <ConcernItem>[]
        : baseConcernItems
              .where(
                (c) =>
                    allowedSet == null || allowedSet.contains(c.originalName),
              )
              .toList();

    final radarMetrics =
        concernItems
            .map(
              (c) => RadarMetric(
                name: c.name,
                score: c.score,
                originalName: c.originalName,
                color: c.color,
              ),
            )
            .toList()
          ..sort((a, b) => a.score.compareTo(b.score));
    final previousRadarMetrics = buildRadarMetrics(
      skinLabelScores: _previousAnalysis?.skinLabelScores,
    );
    // concernItems computed above (unified source for radar + chips)
    if (_selectedCondition == null && concernItems.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _selectedCondition != null) return;
        setState(() => _selectedCondition = concernItems.first.originalName);
      });
    }

    // Use the front marked image when available (React shows front as default view).
    final rawMarked = (result.frontMarkedImageDataUrl?.isNotEmpty == true)
        ? result.frontMarkedImageDataUrl!
        : result.markedImageDataUrl;
    final markedImageUrl = rawMarked.isEmpty
        ? ''
        : rawMarked.startsWith('/')
        ? '${AppConfig.faceAnalysisBaseUrl.replaceAll(RegExp(r'/$'), '')}$rawMarked'
        : rawMarked;

    // ── Layout ────────────────────────────────────────────────────────
    return AppPageScaffold(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(vertical: 16.h, horizontal: 20.w),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: AppLayout.contentMaxWidth(context),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ① Title — slides up first
                _FadeSlideIn(
                  controller: _entryCtrl,
                  delay: 0.0,
                  end: 0.18,
                  child: Text(
                    'Skin Analysis Results',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                SizedBox(height: 20.h),

                // ② Image — slides up a beat after title
                _FadeSlideIn(
                  controller: _entryCtrl,
                  delay: 0.08,
                  end: 0.45,
                  child: Center(
                    child: ResultImageSection(
                      result: result,
                      selectedCondition: _selectedCondition,
                      markedImageUrl: markedImageUrl,
                      imageView: _imageView,
                      onImageViewChanged: (next) {
                        if (!mounted || next == _imageView) return;
                        setState(() => _imageView = next);
                      },
                      capturedImageUrl: ref.watch(
                        capturedImageForSummaryProvider,
                      ),
                      sideCaptures: ref.watch(sideCapturesForResultProvider),
                    ),
                  ),
                ),
                SizedBox(height: 20.h),

                // ③ Tab bar — slides up after image
                _FadeSlideIn(
                  controller: _entryCtrl,
                  delay: 0.22,
                  end: 0.60,
                  child: GlassSection(
                    sigma: 16,
                    child: Row(
                      children: [
                        _AnimatedTab(
                          label: 'Concerns',
                          selected: _tabIndex == 0,
                          onTap: () => setState(() => _tabIndex = 0),
                        ),
                        SizedBox(width: 10.w),
                        if (showOverviewTab) ...[
                          _AnimatedTab(
                            label: 'Overview',
                            selected: _tabIndex == 1,
                            onTap: () => setState(() => _tabIndex = 1),
                          ),
                          SizedBox(width: 10.w),
                        ],
                        _AnimatedTab(
                          label: 'Score',
                          selected: _tabIndex == scoreTabIndex,
                          onTap: () =>
                              setState(() => _tabIndex = scoreTabIndex),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: 20.h),

                // ④ Score card — always mounted for prefetch, hidden off-stage
                if (result.skinScore != null)
                  Offstage(
                    offstage: _tabIndex != scoreTabIndex,
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 24.h),
                      child: SkinScoreCard(
                        score: result.skinScore!,
                        isVisible: _tabIndex == scoreTabIndex,
                      ),
                    ),
                  ),

                // ⑤ Tab content — crossfade + slide between tabs
                _FadeSlideIn(
                  controller: _entryCtrl,
                  delay: 0.35,
                  end: 0.80,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 380),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) {
                      final offsetAnim =
                          Tween<Offset>(
                            begin: const Offset(0, 0.06),
                            end: Offset.zero,
                          ).animate(
                            CurvedAnimation(
                              parent: animation,
                              curve: Curves.easeOutCubic,
                            ),
                          );
                      return FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: offsetAnim,
                          child: child,
                        ),
                      );
                    },
                    child: KeyedSubtree(
                      key: ValueKey<int>(_tabIndex),
                      child: _buildTabContent(
                        context,
                        result: result,
                        radarMetrics: radarMetrics,
                        previousRadarMetrics: previousRadarMetrics,
                        concernItems: concernItems,
                        segmentationLoading: waitForSegmentation,
                        showOverviewTab: showOverviewTab,
                      ),
                    ),
                  ),
                ),

                // ⑥ Continue button
                _FadeSlideIn(
                  controller: _entryCtrl,
                  delay: 0.50,
                  end: 1.0,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      AppGradientButton(
                        label: _continueNavigating ? 'Continue…' : 'Continue',
                        onPressed: _continueNavigating ? null : _continueAfterResults,
                        minHeight: 56,
                        borderRadius: 12.r,
                        padding: EdgeInsets.symmetric(
                          horizontal: 48,
                          vertical: 8,
                        ),
                        fontSize: Theme.of(
                          context,
                        ).textTheme.labelLarge?.fontSize,
                        widthMode: AppGradientButtonWidth.fit,
                      ),
                      SizedBox(height: 32.h),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Tab content builder ─────────────────────────────────────────────────
  Widget _buildTabContent(
    BuildContext context, {
    required FaceAnalysisResult result,
    required List<RadarMetric> radarMetrics,
    required List<RadarMetric> previousRadarMetrics,
    required List<ConcernItem> concernItems,
    required bool segmentationLoading,
    required bool showOverviewTab,
  }) {
    if (!showOverviewTab) {
      switch (_tabIndex) {
        case 0:
          return _buildConcernsTab(
            context,
            result: result,
            concernItems: concernItems,
            segmentationLoading: segmentationLoading,
          );
        case 1:
          return _buildScoreTab(context, result: result);
        default:
          return const SizedBox.shrink();
      }
    }

    switch (_tabIndex) {
      case 0:
        return _buildConcernsTab(
          context,
          result: result,
          concernItems: concernItems,
          segmentationLoading: segmentationLoading,
        );
      case 1:
        return _buildOverviewTab(
          context,
          result: result,
          radarMetrics: radarMetrics,
          previousRadarMetrics: previousRadarMetrics,
          segmentationLoading: segmentationLoading,
        );
      case 2:
        return _buildScoreTab(context, result: result);
      default:
        return const SizedBox.shrink();
    }
  }

  static const Set<String> _pipelineConditionsFrontOnly = <String>{
    'Hydration',
    'Oxygen',
    'Smoothness',
    'Dullness',
    'Uneven Skintone',
  };

  String _effectiveImageView({
    required FaceAnalysisResult result,
    required Map<String, String?> sideCaptures,
    required String? selectedCondition,
  }) {
    if (selectedCondition != null &&
        _pipelineConditionsFrontOnly.contains(selectedCondition)) {
      return 'front';
    }

    final sideMarked = result.sideMarkedImageDataUrls ?? const <String, String?>{};
    final hasLeft =
        (sideCaptures['left']?.isNotEmpty ?? false) ||
        (sideMarked['left']?.isNotEmpty ?? false);
    final hasRight =
        (sideCaptures['right']?.isNotEmpty ?? false) ||
        (sideMarked['right']?.isNotEmpty ?? false);

    return switch (_imageView) {
      'left' => hasLeft ? 'left' : 'front',
      'right' => hasRight ? 'right' : 'front',
      _ => 'front',
    };
  }

  List<SkinDetectionItem> _detectionsForView(
    FaceAnalysisResult result,
    String view,
  ) {
    if (view == 'front') {
      return (result.frontDetections ?? result.detections);
    }
    return (result.sideDetectionsByKey?[view] ?? const <SkinDetectionItem>[]);
  }

  List<SkinDetectionItem> _filterDetectionsForSelectedCondition(
    List<SkinDetectionItem> detections,
    String? selectedCondition,
  ) {
    final sel = selectedCondition?.trim() ?? '';
    if (sel.isEmpty) return const <SkinDetectionItem>[];
    return detections
        .where(
          (d) =>
              d.className == sel ||
              getConditionDisplayName(d.className) == sel ||
              getConditionDisplayName(d.className).toLowerCase() ==
                  sel.toLowerCase(),
        )
        .toList();
  }

  static String _displayRegionKey(String raw, {required bool mirrored}) {
    final key = raw.trim();
    if (!mirrored) return key;
    if (key == 'left_cheek') return 'right_cheek';
    if (key == 'right_cheek') return 'left_cheek';
    return key;
  }

  static String _prettyRegionLabel(String rawKey) =>
      rawKey.replaceAll('_', ' ').trim();

  Widget _buildRegionBreakdown(
    BuildContext context, {
    required FaceAnalysisResult result,
    required String? selectedCondition,
    required String effectiveView,
    required bool isDisplayMirrored,
  }) {
    final base = _detectionsForView(result, effectiveView);
    final filtered = _filterDetectionsForSelectedCondition(base, selectedCondition);

    final totals = <String, int>{};
    final lowCounts = <String, int>{};

    for (final d in filtered) {
      final rawRegion = (d.region?.trim().isNotEmpty ?? false)
          ? d.region!.trim()
          : (d.matchedRegions != null && d.matchedRegions!.isNotEmpty)
              ? d.matchedRegions!.first.trim()
              : '';
      if (rawRegion.isEmpty) continue;
      final regionKey = _displayRegionKey(rawRegion, mirrored: isDisplayMirrored);
      totals[regionKey] = (totals[regionKey] ?? 0) + 1;
      if (d.lowConfidence == true) {
        lowCounts[regionKey] = (lowCounts[regionKey] ?? 0) + 1;
      }
    }

    final entries = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final title = entries.length == 1 ? 'Detected region' : 'Detected regions';

    return GlassSection(
      sigma: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 10.h),
          if (entries.isEmpty)
            Text(
              'No mapped region for this selection in this view.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final e in entries)
                  Padding(
                    padding: EdgeInsets.only(bottom: 6.h),
                    child: Text(
                      () {
                        final label = _prettyRegionLabel(e.key);
                        final low = lowCounts[e.key] ?? 0;
                        if (low <= 0) return '$label: ${e.value}';
                        return '$label: ${e.value} (${low} low confidence)';
                      }(),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  // ── Overview tab ────────────────────────────────────────────────────────
  Widget _buildOverviewTab(
    BuildContext context, {
    required FaceAnalysisResult result,
    required List<RadarMetric> radarMetrics,
    required List<RadarMetric> previousRadarMetrics,
    required bool segmentationLoading,
  }) {
    if (segmentationLoading) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 24.h),
        child: const Center(
          child: CircularProgressIndicator(color: AppColors.textSecondary),
        ),
      );
    }
    if (radarMetrics.isEmpty) return const SizedBox.shrink();
    final planFlagsAsync = ref.watch(skinAnalysisPlanFlagsProvider);
    final planFlags =
        planFlagsAsync.valueOrNull ?? SkinAnalysisPlanFlags.fromPlan(null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Overview',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        SizedBox(height: 12.h),
        if (_previousLoading)
          SizedBox(
            height: 420.h,
            child: const Center(
              child: CircularProgressIndicator(color: AppColors.textSecondary),
            ),
          )
        else if (previousRadarMetrics.isNotEmpty &&
            planFlags.enableBeforeRadarChart) ...[
          // Before/After sub-tabs with crossfade
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: GlassSection(
              key: const ValueKey('subtab-bar'),
              sigma: 16,
              child: Row(
                children: [
                  _AnimatedTab(
                    label: 'Before',
                    selected: _overviewRadarSubTab == 0,
                    onTap: () => setState(() => _overviewRadarSubTab = 0),
                    fontSize: Theme.of(context).textTheme.bodyMedium?.fontSize,
                    minHeight: 40,
                  ),
                  SizedBox(width: 10.w),
                  _AnimatedTab(
                    label: 'After',
                    selected: _overviewRadarSubTab == 1,
                    onTap: () => setState(() => _overviewRadarSubTab = 1),
                    fontSize: Theme.of(context).textTheme.bodyMedium?.fontSize,
                    minHeight: 40,
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: 12.h),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              final slide =
                  Tween<Offset>(
                    begin: const Offset(0.04, 0),
                    end: Offset.zero,
                  ).animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: Curves.easeOutCubic,
                    ),
                  );
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(position: slide, child: child),
              );
            },
            child: KeyedSubtree(
              key: ValueKey<int>(_overviewRadarSubTab),
              child: _overviewRadarSubTab == 0
                  ? Column(
                      children: [
                        if (_previousAnalysis?.skinScore != null)
                          Padding(
                            padding: EdgeInsets.only(bottom: 8.h),
                            child: Text(
                              'Before Score: ${_previousAnalysis!.skinScore!.round()}',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                        Center(
                          child: SkinRadarChart(
                            metrics: previousRadarMetrics,
                            selectedCondition: null,
                          ),
                        ),
                      ],
                    )
                  : Center(
                      child: SkinRadarChart(
                        metrics: radarMetrics,
                        selectedCondition: _selectedCondition,
                        onMetricSelected: (name) => setState(() {
                          _selectedCondition = _selectedCondition == name
                              ? null
                              : name;
                        }),
                      ),
                    ),
            ),
          ),
        ] else
          Center(
            child: SkinRadarChart(
              metrics: radarMetrics,
              selectedCondition: _selectedCondition,
              onMetricSelected: (name) => setState(() {
                _selectedCondition = _selectedCondition == name ? null : name;
              }),
            ),
          ),
        SizedBox(height: 24.h),
      ],
    );
  }

  // ── Concerns tab ─────────────────────────────────────────────────────────
  Widget _buildConcernsTab(
    BuildContext context, {
    required FaceAnalysisResult result,
    required List<ConcernItem> concernItems,
    required bool segmentationLoading,
  }) {
    final planFlagsAsync = ref.watch(skinAnalysisPlanFlagsProvider);
    final planFlags =
        planFlagsAsync.valueOrNull ?? SkinAnalysisPlanFlags.fromPlan(null);

    if (segmentationLoading) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 24.h),
        child: const Center(
          child: CircularProgressIndicator(color: AppColors.textSecondary),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Condition detail panel — animates in/out with size + fade ──
        AnimatedSize(
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              final slide =
                  Tween<Offset>(
                    begin: const Offset(0, -0.12),
                    end: Offset.zero,
                  ).animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: Curves.easeOutCubic,
                    ),
                  );
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(position: slide, child: child),
              );
            },
            child: _selectedCondition != null
                ? Padding(
                    key: ValueKey<String>(_selectedCondition!),
                    padding: EdgeInsets.only(bottom: 20.h),
                    child: SizedBox(
                      height: 150.h,
                      child: GlassSection(
                        sigma: 16,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              getConditionDisplayName(_selectedCondition),
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(
                                    color: getConditionColor(
                                      _selectedCondition!,
                                    ),
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                            SizedBox(height: 8.h),
                            Builder(
                              builder: (context) {
                                final narrative = _conditionNarrative(
                                  _selectedCondition,
                                  result,
                                  enableOllamaDescriptions:
                                      planFlags.enableOllamaDescriptions,
                                  narrativeDebugOnce:
                                      _insightNarrativeDebugOnce,
                                );
                                final isPending =
                                    planFlags.enableOllamaDescriptions &&
                                    (result.aiConditionDescriptionsPending ||
                                        (result.aiConditionDescriptions ==
                                                null ||
                                            result
                                                .aiConditionDescriptions!
                                                .isEmpty));
                                if (isPending &&
                                    narrative.trim() == 'Generating insight…') {
                                  return GlassSkeleton(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        SkeletonBox(
                                          height: 12.h,
                                          width: 260.w,
                                          radius: 10,
                                        ),
                                        SizedBox(height: 10.h),
                                        SkeletonBox(
                                          height: 12.h,
                                          width: 300.w,
                                          radius: 10,
                                        ),
                                        SizedBox(height: 10.h),
                                        SkeletonBox(
                                          height: 12.h,
                                          width: 220.w,
                                          radius: 10,
                                        ),
                                      ],
                                    ),
                                  );
                                }
                                return Text(
                                  narrative,
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(color: AppColors.textPrimary),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : const SizedBox.shrink(key: ValueKey('no-condition')),
          ),
        ),

        // ── Concern chips — staggered entry ───────────────────────────
        if (concernItems.isNotEmpty) ...[
          Text(
            'Concerns',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 12.h),
          _StaggeredChips(
            items: concernItems,
            selectedCondition: _selectedCondition,
            onTap: (item) {
              if (_selectedCondition == item.originalName) return;
              setState(() => _selectedCondition = item.originalName);
            },
          ),
          SizedBox(height: 16.h),
        ],

        if (_selectedCondition != null) ...[
          Builder(
            builder: (context) {
              final sideCaptures = ref.watch(sideCapturesForResultProvider);
              final effectiveView = _effectiveImageView(
                result: result,
                sideCaptures: sideCaptures,
                selectedCondition: _selectedCondition,
              );
              final isDisplayMirrored = ref.watch(isDisplayMirroredProvider);
              return _buildRegionBreakdown(
                context,
                result: result,
                selectedCondition: _selectedCondition,
                effectiveView: effectiveView,
                isDisplayMirrored: isDisplayMirrored,
              );
            },
          ),
          SizedBox(height: 16.h),
        ],
      ],
    );
  }

  // ── Score tab ─────────────────────────────────────────────────────────────
  Widget _buildScoreTab(
    BuildContext context, {
    required FaceAnalysisResult result,
  }) {
    if (result.skinScore == null) {
      return Text(
        'Skin score is not available for this analysis.',
        textAlign: TextAlign.center,
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
      );
    }
    return const SizedBox.shrink(); // score card is mounted via Offstage above
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _FadeSlideIn
//
// Drives a fade + upward slide using a slice of the parent animation controller.
// [delay] and [end] are fractions of the controller's total duration [0..1].
// ─────────────────────────────────────────────────────────────────────────────
class _FadeSlideIn extends StatelessWidget {
  const _FadeSlideIn({
    required this.controller,
    required this.delay,
    required this.end,
    required this.child,
  });

  final AnimationController controller;
  final double delay; // fraction: when to start [0..1]
  final double end; // fraction: when to finish [0..1]
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final interval = CurvedAnimation(
      parent: controller,
      curve: Interval(delay, end, curve: Curves.easeOutCubic),
    );
    return AnimatedBuilder(
      animation: interval,
      builder: (context, _) {
        final t = interval.value;
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 28.0 * (1 - t)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _AnimatedTab
//
// Wraps SelectableGlassChip with a scale bounce on tap.
// ─────────────────────────────────────────────────────────────────────────────
class _AnimatedTab extends StatefulWidget {
  const _AnimatedTab({
    required this.label,
    required this.selected,
    required this.onTap,
    this.fontSize,
    this.minHeight = 44.0,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double? fontSize;
  final double minHeight;

  @override
  State<_AnimatedTab> createState() => _AnimatedTabState();
}

class _AnimatedTabState extends State<_AnimatedTab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 120),
    lowerBound: 0.0,
    upperBound: 1.0,
  );

  void _onTap() {
    _ctrl.forward().then((_) => _ctrl.reverse());
    widget.onTap();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, child) =>
            Transform.scale(scale: 1.0 - _ctrl.value * 0.04, child: child),
        child: SelectableGlassChip(
          label: widget.label,
          selected: widget.selected,
          onTap: _onTap,
          minHeight: widget.minHeight,
          chipPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          chipRadius: 8,
          fontSize:
              widget.fontSize ??
              Theme.of(context).textTheme.bodyLarge?.fontSize,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _StaggeredChips
//
// Renders concern chips with a cascading fade+slide entry each time the widget
// is (re)inserted into the tree (i.e. every time the Concerns tab is shown).
// ─────────────────────────────────────────────────────────────────────────────
class _StaggeredChips extends StatefulWidget {
  const _StaggeredChips({
    required this.items,
    required this.selectedCondition,
    required this.onTap,
  });

  final List<ConcernItem> items;
  final String? selectedCondition;
  final void Function(ConcernItem) onTap;

  @override
  State<_StaggeredChips> createState() => _StaggeredChipsState();
}

class _StaggeredChipsState extends State<_StaggeredChips>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 300 + widget.items.length * 55),
  )..forward();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.items.length;
    // Stagger window per chip: each chip gets ~55 ms slot
    const perChipMs = 55;
    final totalMs = 300 + total * perChipMs;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Fixed-column layout: incomplete last row stays in the first columns
        // (no centering). This avoids a big "right gap" while keeping equal
        // spacing between items.
        final spacing = 12.w;
        final cols = constraints.maxWidth < 340 ? 3 : 4;
        final tileW = (constraints.maxWidth - (spacing * (cols - 1))) / cols;

        return Wrap(
          alignment: WrapAlignment.start,
          spacing: spacing,
          runSpacing: 12.h,
          children: List.generate(total, (i) {
            final start = (i * perChipMs) / totalMs;
            final end = ((i * perChipMs) + 280) / totalMs;
            final interval = CurvedAnimation(
              parent: _ctrl,
              curve: Interval(
                start.clamp(0.0, 1.0),
                end.clamp(0.0, 1.0),
                curve: Curves.easeOutCubic,
              ),
            );
            final item = widget.items[i];
            final isSelected = widget.selectedCondition == item.originalName;

            return SizedBox(
              width: tileW,
              child: Center(
                child: AnimatedBuilder(
                  animation: interval,
                  builder: (context, child) => Opacity(
                    opacity: interval.value,
                    child: Transform.translate(
                      offset: Offset(0, 14 * (1 - interval.value)),
                      child: child,
                    ),
                  ),
                  child: _TapScaleChip(
                    child: SkinConcernChip(
                      label: item.name,
                      percent: item.score.round().clamp(0, 100),
                      color: item.color,
                      isActive: isSelected,
                      onTap: () => widget.onTap(item),
                      size: tileW,
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _TapScaleChip
//
// Wraps any child with a subtle scale-down on press.
// ─────────────────────────────────────────────────────────────────────────────
class _TapScaleChip extends StatefulWidget {
  const _TapScaleChip({required this.child});
  final Widget child;

  @override
  State<_TapScaleChip> createState() => _TapScaleChipState();
}

class _TapScaleChipState extends State<_TapScaleChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 100),
    lowerBound: 0.0,
    upperBound: 1.0,
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _ctrl.forward(),
      onTapUp: (_) => _ctrl.reverse(),
      onTapCancel: () => _ctrl.reverse(),
      behavior: HitTestBehavior.translucent,
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, child) =>
            Transform.scale(scale: 1.0 - _ctrl.value * 0.06, child: child),
        child: widget.child,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Helpers (unchanged from original)
// ─────────────────────────────────────────────────────────────────────────────
String _conditionNarrative(
  String? condition,
  FaceAnalysisResult result, {
  required bool enableOllamaDescriptions,
  required Set<String> narrativeDebugOnce,
}) {
  if (condition == null || condition.isEmpty) return '';
  if (!enableOllamaDescriptions) {
    return getStaticConditionDescription(condition);
  }
  final ai = result.aiConditionDescriptions;
  final keysToTry = _descriptionKeysForCondition(condition);
  if (ai != null) {
    for (final key in keysToTry) {
      if (key.isEmpty) continue;
      final v = ai[key];
      if (v != null && v.isNotEmpty) return v;
    }
    for (final e in ai.entries) {
      final match = keysToTry.any(
        (t) => t.toLowerCase() == e.key.toLowerCase(),
      );
      if (match && e.value.isNotEmpty) return e.value;
    }
  }
  if (kDebugMode) {
    final sig =
        '${result.sessionId ?? "no-sid"}|$condition|${ai?.length ?? -1}';
    if (narrativeDebugOnce.add(sig)) {
      print(
        '[InsightDebug] no API text for condition="$condition" '
        'triedKeys=$keysToTry aiMapNull=${ai == null} '
        'aiKeys=${ai?.keys.toList()}',
      );
    }
  }
  return 'Generating insight…';
}

List<String> _descriptionKeysForCondition(String condition) {
  final extra = switch (condition) {
    'Dark circle' => ['Under-Eye', 'Under-eye', 'Under eye'],
    'Acne' => ['Breakouts'],
    'Eye Bags' => [
      'Under-Eye Puffiness',
      'Under eye puffiness',
      'Under-eye puffiness',
    ],
    _ => <String>[],
  };
  return [condition, ...extra];
}
