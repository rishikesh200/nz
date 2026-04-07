import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';
import 'package:skeletonizer/skeletonizer.dart';

import 'package:nyufaz/core/layout/app_layout.dart';
import 'package:nyufaz/core/providers/session_provider.dart';
import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/core/widgets/common/app_page_scaffold.dart';
import 'package:nyufaz/core/widgets/common/glass_surface.dart';
import 'package:nyufaz/core/widgets/common/app_gradient_button.dart';
import 'package:flutter/foundation.dart';
import 'package:nyufaz/features/face_analysis/config/skin_condition_config.dart';
import 'package:nyufaz/features/face_analysis/models/aqi_result.dart';
import 'package:nyufaz/features/face_analysis/models/routine_result.dart';
import 'package:nyufaz/features/face_analysis/providers/face_analysis_provider.dart';
import 'package:nyufaz/features/face_analysis/widgets/concern_chip_old.dart';
import 'package:nyufaz/features/session_app_data/models/session_app_data_models.dart';
import 'package:nyufaz/features/session_app_data/providers/session_app_data_providers.dart';

const String _kSummarySkeletonParagraph =
    'Your personalized skin summary will appear here once analysis completes. '
    'We combine your scan, goals, and local environment to tailor guidance '
    'for your morning and evening routine.';

List<String> _summarySkeletonMorningSteps() => List<String>.generate(
      4,
      (i) =>
          'Morning step ${i + 1}: gentle cleanse, treat, moisturize, and protect with SPF.',
    );

List<String> _summarySkeletonEveningSteps() => List<String>.generate(
      3,
      (i) =>
          'Evening step ${i + 1}: remove impurities and support overnight recovery.',
    );

List<ConcernItem> _summarySkeletonConcernItems() => [
      (
        name: 'Hydration',
        originalName: 'Hydration',
        score: 72,
        color: getConditionColor('Hydration'),
      ),
      (
        name: 'Smoothness',
        originalName: 'Smoothness',
        score: 74,
        color: getConditionColor('Smoothness'),
      ),
      (
        name: 'Dullness',
        originalName: 'Dullness',
        score: 62,
        color: getConditionColor('Dullness'),
      ),
    ];

/// Summary screen: personalized AI routine, profile, data card, AI summary tabs, solutions.
/// AQI and generate-routine load async when screen opens; they never block skin analysis.
class SummaryScreen extends ConsumerStatefulWidget {
  const SummaryScreen({super.key});

  @override
  ConsumerState<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends ConsumerState<SummaryScreen> {
  bool _routineLoadStarted = false;
  bool _routineLoading = false;
  RoutineResult? _routineResult;
  AqiResult? _aqiResult;
  bool _routineError = false;
  bool _isGeneratingPdf = false;
  bool _isSharingWhatsApp = false;
  bool _isSendingEmail = false;

  /// Fallback summary text when API not used or failed.
  String _buildFallbackSummaryText(SessionState session) {
    final goals = session.skinGoals.isNotEmpty
        ? session.skinGoals.join(' and ')
        : 'improving overall skin health';
    final skinType = session.customerSkinType.isNotEmpty
        ? session.customerSkinType.toLowerCase()
        : 'your';
    return 'According to the assessment, your skin health is classified as excellent. '
        'Your analysis reveals $skinType skin with no significant concerns. '
        'The key goals you\'ve set are to $goals. '
        'Your skin is in a good phase for establishing effective routines. '
        'Implement the tailored routine to help you meet your skin goals.';
  }

  List<String> _buildFallbackMorningRoutineSteps(SessionState session) {
    return [
      'Cleanse your face with a gentle cleanser suitable for your skin type',
      'Layer an antioxidant shield serum to defend from urban pollution',
      'Apply a light, non-comedogenic moisturizer to hydrate without clogging pores',
      'Finish with a broad-spectrum SPF 30 or higher sunscreen',
    ];
  }

  List<String> _buildFallbackEveningRoutineSteps(SessionState session) {
    return [
      'Start by removing all maaaakeup, then cleanse your face with a gentle cleanser',
      'Apply a nourishing night cream or facial oil',
    ];
  }

  /// Load AQI + generate-routine in background; does not block build or skin analysis.
  Future<void> _loadRoutineIfNeeded() async {
    if (_routineLoadStarted) return;
    _routineLoadStarted = true;
    final faceResult = ref.read(faceAnalysisResultProvider);
    final session = ref.read(sessionProvider);
    final client = ref.read(faceAnalysisApiClientProvider);
    if (faceResult == null) {
      if (mounted) setState(() => _routineError = true);
      return;
    }
    if (mounted) setState(() => _routineLoading = true);

    final appToken = session.appSessionToken.trim();
    final SessionSummaryAppData summaryCfg;
    if (appToken.isNotEmpty) {
      summaryCfg = await ref.read(summaryAppDataProvider.future);
    } else {
      summaryCfg = SessionSummaryAppData.withoutAppSessionToken;
    }

    AqiResult? aqi = ref.read(latestAqiResultProvider);
    if (aqi != null && mounted) {
      setState(() => _aqiResult = aqi);
    }
    try {
      // Reuse AQI fetched on Score screen when available.
      // If not available (deep link / cold open), fallback to fetching here.
      if (aqi == null) {
        final serviceEnabled = await Geolocator.isLocationServiceEnabled();
        if (kDebugMode) {
          // ignore: avoid_print
          print('[Summary AQI] location service enabled: $serviceEnabled');
        }
        var permission = await Geolocator.checkPermission();
        if (kDebugMode) {
          // ignore: avoid_print
          print('[Summary AQI] permission before request: $permission');
        }
        // Always request if not already granted (shows system permission dialog when denied).
        if (permission == LocationPermission.denied ||
            permission == LocationPermission.deniedForever) {
          permission = await Geolocator.requestPermission();
          if (kDebugMode) {
            // ignore: avoid_print
            print('[Summary AQI] permission after request: $permission');
          }
        }
        if (permission == LocationPermission.deniedForever) {
          if (kDebugMode) {
            // ignore: avoid_print
            print(
              '[Summary AQI] permission permanently denied; open app settings to enable',
            );
          }
          // Optionally: await Geolocator.openAppSettings();
        } else if (permission != LocationPermission.denied &&
            permission != LocationPermission.deniedForever) {
          final pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              timeLimit: Duration(seconds: 8),
              accuracy: LocationAccuracy.medium,
            ),
          );
          if (kDebugMode) {
            // ignore: avoid_print
            print(
              '[Summary AQI] position: lat=${pos.latitude} lon=${pos.longitude}',
            );
          }
          aqi = await client.getAqi(pos.latitude, pos.longitude);
          if (kDebugMode) {
            // ignore: avoid_print
            print(
              '[Summary AQI] result: ${aqi != null ? "success aqi=${aqi.aqi} temp=${aqi.temperature} uv=${aqi.uvIndex} location=${aqi.location}" : "null/failed"}',
            );
          }
          if (mounted && aqi != null) {
            setState(() => _aqiResult = aqi);
            ref.read(latestAqiResultProvider.notifier).state = aqi;
          }
        } else if (kDebugMode) {
          // ignore: avoid_print
          print('[Summary AQI] location permission denied');
        }
      }
    } catch (e, st) {
      if (kDebugMode) {
        // ignore: avoid_print
        print('[Summary AQI] error: $e');
        debugPrintStack(stackTrace: st);
      }
      // Continue without AQI
    }
    final userData = <String, dynamic>{
      if (session.customerName.isNotEmpty) 'name': session.customerName,
      if (session.customerAge.isNotEmpty)
        'age': int.tryParse(session.customerAge.trim()),
      if (session.customerGender.isNotEmpty) 'gender': session.customerGender,
      if (session.customerSkinType.isNotEmpty)
        'skin_type': session.customerSkinType,
    };

    // Use the original captured image (not annotated/marked) so backend can compute skin_age.
    final capturedImageDataUrl = ref.read(capturedImageForSummaryProvider);
    if (kDebugMode) {
      // ignore: avoid_print
      print('[Summary generate-routine] calling API...');
    }
    final planFlags = await ref.read(skinAnalysisPlanFlagsProvider.future);
    final allowedSet = await ref.read(allowedConditionsProvider.future);
    final routine = await client.generateRoutine(
      sessionId: faceResult.sessionId,
      faceResult: faceResult,
      userData: userData,
      skinGoals: session.skinGoals,
      aqiData: aqi,
      capturedImageDataUrl: capturedImageDataUrl,
      includeSessionIdForLookup: true,
      appSessionToken: appToken.isEmpty ? null : appToken,
      useOllamaForRoutine: planFlags.enableOllamaRoutine,
      useOllamaForSummary: planFlags.enableOllamaSummary,
      aiGeneratedSummary:
          summaryCfg.aiGeneratedSummaryForRoutineBody(appToken.isNotEmpty),
      allowedDetectionClassNames: allowedSet,
    );
    // Compute skin age separately to avoid backend save-time issues.
    // This still lets us show "skin_age" on the Summary screen.
    num? skinAge;
    final parsedAge = int.tryParse(session.customerAge.trim());
    final ageForSkinAge = parsedAge ?? 25; // Backend requires an integer age
    if (capturedImageDataUrl != null && capturedImageDataUrl.isNotEmpty) {
      skinAge = await client.computeSkinAge(
        capturedImageDataUrl: capturedImageDataUrl,
        age: ageForSkinAge,
      );
    }
    if (kDebugMode) {
      // ignore: avoid_print
      print(
        '[Summary generate-routine] result: ${routine != null ? "success summary=${routine.summary.length} morning=${routine.morning.length} evening=${routine.evening.length}" : "null/failed"}',
      );
    }
    if (!mounted) return;
    setState(() {
      _routineLoading = false;
      _routineResult = (routine != null && skinAge != null)
          ? RoutineResult(
              success: routine.success,
              summary: routine.summary,
              morning: routine.morning,
              evening: routine.evening,
              skinAge: skinAge,
            )
          : routine;
      _routineError = routine == null;
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Warm app-data in background so CTA routing never blocks.
      ref.read(sessionAppDataWarmupProvider);
      _loadRoutineIfNeeded();
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final customerName = session.customerName.isNotEmpty
        ? session.customerName
        : 'Customer';
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    // Use original captured image (sent to backend), not the marked/annotated image.
    final profileImageDataUrl = ref.watch(capturedImageForSummaryProvider);
    // Same concern list as face analysis result screen (for Concerns tab chips).
    final faceResult = ref.watch(faceAnalysisResultProvider);
    final allowedSet = ref.watch(allowedConditionsProvider).valueOrNull;
    final concernItems = faceResult != null
        ? buildConcernItems(faceResult)
            .where((c) => allowedSet == null || allowedSet.contains(c.originalName))
            .toList()
        : <ConcernItem>[];

    final hasAppToken = session.appSessionToken.trim().isNotEmpty;
    final summaryAsync = ref.watch(summaryAppDataProvider);
    final summaryCfgLoading = hasAppToken && summaryAsync.isLoading;
    final SessionSummaryAppData summaryCfg = summaryAsync.when(
      data: (d) => d,
      loading: () => SessionSummaryAppData.withoutAppSessionToken,
      error: (_, __) => const SessionSummaryAppData(fetchSucceeded: false),
    );
    final showAiSummaryTab =
        summaryCfgLoading || summaryCfg.showAiSummaryTab;
    final showAiRoutineTab =
        summaryCfgLoading || summaryCfg.showAiRoutineTab;
    final showPdfAction = !summaryCfgLoading && summaryCfg.showPdfButton;
    final showEmailAction =
        !summaryCfgLoading && summaryCfg.showEmailButton;

    return AppPageScaffold(
      child: Padding(
        padding: AppLayout.pagePadding(context),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: AppLayout.contentMaxWidth(context),
            ),
            child: _buildContent(
              context,
              session,
              customerName,
              isLandscape,
              aqiResult: _aqiResult,
              routineResult: _routineResult,
              routineLoading: _routineLoading || summaryCfgLoading,
              routineError: _routineError,
              profileImageDataUrl: profileImageDataUrl,
              concernItems: concernItems,
              showAiSummaryTab: showAiSummaryTab,
              showAiRoutineTab: showAiRoutineTab,
              showPdfAction: showPdfAction,
              showEmailAction: showEmailAction,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    SessionState session,
    String customerName,
    bool isLandscape, {
    AqiResult? aqiResult,
    RoutineResult? routineResult,
    required bool routineLoading,
    required bool routineError,
    String? profileImageDataUrl,
    List<ConcernItem> concernItems = const [],
    required bool showAiSummaryTab,
    required bool showAiRoutineTab,
    required bool showPdfAction,
    required bool showEmailAction,
  }) {
    // Use `.r` (min scale) so landscape doesn't blow up widths
    // while shrinking heights (which caused overlap).
    final avatarSize = isLandscape ? 260.r : 300.r;
    final overlap = 40.r; // how much avatar overlaps the data card
    final cardTopPadding = (avatarSize - overlap).clamp(0.0, double.infinity);

    final isPageReady = _routineLoadStarted && !routineLoading;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Align(
        //   alignment: Alignment.topRight,
        //   child: AppGradientButton(
        //     label: 'Home',
        //     onPressed: () => context.go('/'),
        //     borderRadius: 10,
        //     padding: EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        //     fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
        //   ),
        // ),
        // SizedBox(height: 16),
        Stack(
          children: [
            Align(
              alignment: Alignment.center,
              child: Text(
                'Your Personalized AI Routine',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            Align(
              alignment: Alignment.topRight,
              child: _ShareActionsColumn(
                enabled: isPageReady,
                showPdf: showPdfAction,
                showEmail: showEmailAction,
                pdfBusy: _isGeneratingPdf,
                whatsappBusy: _isSharingWhatsApp,
                emailBusy: _isSendingEmail,
                onPdf: () => _handleGeneratePdf(context),
                onWhatsApp: () => _handleShareWhatsApp(context),
                onEmail: () => _handleSendEmail(context),
              ),
            ),
          ],
        ),
        SizedBox(height: 16),
        Stack(
          alignment: Alignment.topCenter,
          clipBehavior: Clip.none,
          children: [
            Padding(
              padding: EdgeInsets.only(top: cardTopPadding),
              child: _DataCard(
                session: session,
                aqiResult: aqiResult,
                skinAge: routineResult?.skinAge,
              ),
            ),
            _ProfileSection(
              imagePath: 'assets/images/summary/summary_profile.png',
              name: customerName,
              size: avatarSize,
              imageDataUrl: profileImageDataUrl,
            ),
          ],
        ),
        SizedBox(height: 26),
        _SummaryCard(
          skeletonMode: routineLoading,
          showAiSummaryTab: showAiSummaryTab,
          showAiRoutineTab: showAiRoutineTab,
          summaryText: routineLoading
              ? _kSummarySkeletonParagraph
              : (routineResult?.summary.isNotEmpty == true
                  ? routineResult!.summary
                  : _buildFallbackSummaryText(session)),
          skinGoals: routineLoading ? const <String>[] : session.skinGoals,
          morningSteps: routineLoading
              ? _summarySkeletonMorningSteps()
              : (routineResult != null && routineResult.morning.isNotEmpty
                  ? routineResult.morning.map((s) => s.step).toList()
                  : _buildFallbackMorningRoutineSteps(session)),
          eveningSteps: routineLoading
              ? _summarySkeletonEveningSteps()
              : (routineResult != null && routineResult.evening.isNotEmpty
                  ? routineResult.evening.map((s) => s.step).toList()
                  : _buildFallbackEveningRoutineSteps(session)),
          skinAge: routineLoading ? null : routineResult?.skinAge,
          concernItems:
              routineLoading ? _summarySkeletonConcernItems() : concernItems,
        ),
        SizedBox(height: 54),
        Text(
          'Your Personalized AI Solutions',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: AppColors.textSecondary,
            fontWeight: FontWeight.bold,
          ),
          textAlign: TextAlign.center,
        ),
        SizedBox(height: 26),
        Align(
          alignment: Alignment.center,
          child: AppGradientButton(
            label: 'Recommended Treatments',
            onPressed: () {
              // Saloon flow: skin-goals (or skip) already happened before this screen.
              if (context.mounted) context.push('/treatments');
            },
            iconPath: 'assets/images/recommended_treatement_icon.png',
            minHeight: 62,
            fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
            widthMode: AppGradientButtonWidth.fit,
            padding: EdgeInsets.symmetric(horizontal: 30, vertical: 10.h),
            borderRadius: 10,
          ),
        ),
        SizedBox(height: 80),
      ],
    );
  }

  List<Map<String, dynamic>> _buildSkinConcernsForShare({
    required Set<String>? allowedConditions,
  }) {
    final faceResult = ref.read(faceAnalysisResultProvider);
    final labelScores = faceResult?.skinScore?.skinLabelScores;
    if (labelScores != null && labelScores.isNotEmpty) {
      final items = labelScores.entries
          .where((e) => allowedConditions == null || allowedConditions.contains(e.key))
          .map(
            (e) => <String, dynamic>{
              'name': e.key,
              'score': (e.value).round(),
            },
          )
          .toList()
        ..sort((a, b) => (a['score'] as int).compareTo(b['score'] as int));
      return items;
    }
    // Fallback: use detections, picking best score per class_name.
    final dets = faceResult?.detections ?? const [];
    final byName = <String, Map<String, dynamic>>{};
    for (final d in dets) {
      final name = d.className;
      if (name.isEmpty) continue;
      if (allowedConditions != null && !allowedConditions.contains(name)) continue;
      final score = (d.score ?? 100).round();
      final existing = byName[name];
      if (existing == null || score < (existing['score'] as int)) {
        byName[name] = {'name': name, 'score': score};
      }
    }
    final out = byName.values.toList()
      ..sort((a, b) => (a['score'] as int).compareTo(b['score'] as int));
    return out;
  }

  Future<void> _handleGeneratePdf(BuildContext context) async {
    if (_isGeneratingPdf) return;
    if (_routineLoading) return;
    final messenger = ScaffoldMessenger.of(context);
    final session = ref.read(sessionProvider);
    final faceResult = ref.read(faceAnalysisResultProvider);
    final client = ref.read(faceAnalysisApiClientProvider);
    final allowedSet = ref.read(allowedConditionsProvider).valueOrNull;
    final pageSetup = ref.read(pageSetupProvider).valueOrNull;
    final capturedImageDataUrl = ref.read(capturedImageForSummaryProvider);
    if (faceResult?.sessionId == null || faceResult!.sessionId!.trim().isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Missing session. Please run analysis again.')),
      );
      return;
    }

    setState(() => _isGeneratingPdf = true);
    try {
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('Downloading PDF…')),
        );
      final summaryText = _routineResult?.summary.isNotEmpty == true
          ? _routineResult!.summary
          : _buildFallbackSummaryText(session);

      final routine = <String, dynamic>{
        'morning': _routineResult != null && _routineResult!.morning.isNotEmpty
            ? _routineResult!.morning.map((s) => s.step).toList()
            : _buildFallbackMorningRoutineSteps(session),
        'evening': _routineResult != null && _routineResult!.evening.isNotEmpty
            ? _routineResult!.evening.map((s) => s.step).toList()
            : _buildFallbackEveningRoutineSteps(session),
      };

      Map<String, dynamic>? pageSetupPayload;
      final bg = pageSetup?.externalFields['background'];
      if (bg is Map) {
        final m = Map<String, dynamic>.from(bg);
        pageSetupPayload = {
          if (m['primary_color'] != null) 'primary_color': m['primary_color'],
          if (m['secondary_color'] != null) 'secondary_color': m['secondary_color'],
          if (m['type'] != null) 'type': m['type'],
          if (m['gradient_angle'] != null) 'gradient_angle': m['gradient_angle'],
        };
      } else if (pageSetup != null) {
        final ext = pageSetup.externalFields;
        if (ext['primary_color'] != null || ext['secondary_color'] != null) {
          pageSetupPayload = {
            if (ext['primary_color'] != null) 'primary_color': ext['primary_color'],
            if (ext['secondary_color'] != null) 'secondary_color': ext['secondary_color'],
          };
        }
      }

      final body = <String, dynamic>{
        'name': session.customerName.isNotEmpty ? session.customerName : 'Customer',
        'summary': summaryText,
        'routine': routine,
        'skin_age': _routineResult?.skinAge,
        'skin_score': faceResult.skinScore?.finalSkinScore,
        'gender': session.customerGender.isNotEmpty ? session.customerGender : null,
        'skin_type': session.customerSkinType.isNotEmpty ? session.customerSkinType : null,
        'age': int.tryParse(session.customerAge.trim()),
        'aqi_data': _aqiResult?.success == true
            ? {
                'success': true,
                'aqi': _aqiResult!.aqi,
                'uv_index': _aqiResult!.uvIndex,
                'temperature': _aqiResult!.temperature,
                'location': _aqiResult!.location,
              }
            : null,
        'skin_concerns': _buildSkinConcernsForShare(allowedConditions: allowedSet),
        'user_image': capturedImageDataUrl,
        'page_setup': pageSetupPayload,
        'session_id': faceResult.sessionId,
        if (session.appSessionToken.trim().isNotEmpty)
          'app_session_token': session.appSessionToken.trim(),
      };

      final bytes = await client.generateReportPdf(body: body);
      final dir = await _resolvePdfSaveDirectory();
      final safeName = (session.customerName.isNotEmpty ? session.customerName : 'customer')
          .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '-');
      final file = File(
        '${dir.path}${Platform.pathSeparator}skin-report-$safeName-${DateTime.now().toIso8601String().substring(0, 10)}.pdf',
      );
      await file.writeAsBytes(bytes, flush: true);
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('PDF downloaded successfully')),
        );
    } catch (e) {
      if (!mounted) return;
      messenger
        ..clearSnackBars()
        ..showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _isGeneratingPdf = false);
    }
  }

  Future<Directory> _resolvePdfSaveDirectory() async {
    if (Platform.isAndroid) {
      // Try to save into user-visible Downloads on Android.
      final storageStatus = await Permission.storage.request();
      if (storageStatus.isGranted || storageStatus.isLimited) {
        final downloadDir = Directory('/storage/emulated/0/Download');
        if (await downloadDir.exists()) {
          return downloadDir;
        }
      }
      // Fallback for newer Android versions where broad storage may be denied.
      final extDir = await getExternalStorageDirectory();
      if (extDir != null) return extDir;
      return getApplicationDocumentsDirectory();
    }

    final downloads = await getDownloadsDirectory();
    if (downloads != null) return downloads;
    return getApplicationDocumentsDirectory();
  }

  Future<void> _handleShareWhatsApp(BuildContext context) async {
    if (_routineLoading) return;
    if (_isSharingWhatsApp) return;
    final messenger = ScaffoldMessenger.of(context);
    final session = ref.read(sessionProvider);
    final faceResult = ref.read(faceAnalysisResultProvider);
    final allowedSet = ref.read(allowedConditionsProvider).valueOrNull;

    final userName = session.customerName.isNotEmpty ? session.customerName : 'Customer';
    final skinScore = faceResult?.skinScore?.finalSkinScore;
    final summaryText = _routineResult?.summary.isNotEmpty == true
        ? _routineResult!.summary
        : _buildFallbackSummaryText(session);
    final shortSummary =
        summaryText.length > 300 ? '${summaryText.substring(0, 300)}...' : summaryText;
    final concerns = _buildSkinConcernsForShare(allowedConditions: allowedSet);

    final parts = <String>[
      '*Your Personalized AI Routine*',
      "*$userName's Skin Analysis Report*",
      '',
      '*Profile*',
      if (_routineResult?.skinAge != null) 'Skin Age: ${_routineResult!.skinAge!.toStringAsFixed(0)}',
      if (skinScore != null) 'Skin Score: ${skinScore.toStringAsFixed(0)}',
      '',
      '*AI Summary*',
      shortSummary,
      '',
      if (concerns.isNotEmpty) '*Concerns*',
      for (final c in concerns) '• ${c['name']} (${c['score']}%)',
    ];

    setState(() => _isSharingWhatsApp = true);
    try {
      messenger
        ..clearSnackBars()
        ..showSnackBar(const SnackBar(content: Text('Opening share…')));
      await SharePlus.instance.share(
        ShareParams(text: parts.join('\n')),
      );
      messenger
        ..clearSnackBars()
        ..showSnackBar(const SnackBar(content: Text('Share opened')));
    } catch (_) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(const SnackBar(content: Text('Could not open share')));
    } finally {
      if (mounted) setState(() => _isSharingWhatsApp = false);
    }
  }

  Future<void> _handleSendEmail(BuildContext context) async {
    if (_isSendingEmail) return;
    if (_routineLoading) return;
    final messenger = ScaffoldMessenger.of(context);
    final session = ref.read(sessionProvider);
    final faceResult = ref.read(faceAnalysisResultProvider);
    final client = ref.read(faceAnalysisApiClientProvider);
    final allowedSet = ref.read(allowedConditionsProvider).valueOrNull;
    final capturedImage = ref.read(capturedImageForSummaryProvider);
    final email = session.customerEmail.trim();
    if (email.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No email found. Please add email first.')),
      );
      return;
    }
    if (faceResult?.sessionId == null || faceResult!.sessionId!.trim().isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Missing session. Please run analysis again.')),
      );
      return;
    }

    setState(() => _isSendingEmail = true);
    try {
      messenger
        ..clearSnackBars()
        ..showSnackBar(const SnackBar(content: Text('Sending email…')));
      final summaryText = _routineResult?.summary.isNotEmpty == true
          ? _routineResult!.summary
          : _buildFallbackSummaryText(session);
      final routine = <String, dynamic>{
        'morning': _routineResult != null && _routineResult!.morning.isNotEmpty
            ? _routineResult!.morning.map((s) => s.step).toList()
            : _buildFallbackMorningRoutineSteps(session),
        'evening': _routineResult != null && _routineResult!.evening.isNotEmpty
            ? _routineResult!.evening.map((s) => s.step).toList()
            : _buildFallbackEveningRoutineSteps(session),
      };
      final concerns = _buildSkinConcernsForShare(allowedConditions: allowedSet);

      final body = <String, dynamic>{
        'email': email,
        'name': session.customerName.isNotEmpty ? session.customerName : 'Customer',
        'summary': summaryText,
        'routine': routine,
        'skin_age': _routineResult?.skinAge,
        'skin_score': faceResult.skinScore?.finalSkinScore,
        'location': _aqiResult?.location,
        'captured_image': capturedImage ?? faceResult.markedImageDataUrl,
        'skin_concerns': concerns,
        'session_id': faceResult.sessionId,
        if (session.appSessionToken.trim().isNotEmpty)
          'app_session_token': session.appSessionToken.trim(),
      };

      await client.sendAnalysisEmail(body: body);
      if (!mounted) return;
      messenger
        ..clearSnackBars()
        ..showSnackBar(
        const SnackBar(content: Text('Report sent to email successfully')),
      );
    } catch (e) {
      if (!mounted) return;
      messenger
        ..clearSnackBars()
        ..showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _isSendingEmail = false);
    }
  }
}

class _ShareActionsColumn extends StatelessWidget {
  const _ShareActionsColumn({
    required this.enabled,
    required this.showPdf,
    required this.showEmail,
    required this.pdfBusy,
    required this.whatsappBusy,
    required this.emailBusy,
    required this.onPdf,
    required this.onWhatsApp,
    required this.onEmail,
  });

  final bool enabled;
  /// Saloon app-data `download_pdf_template === 'yes'`.
  final bool showPdf;
  /// Saloon app-data `email_delivery === 'yes'`.
  final bool showEmail;
  final bool pdfBusy;
  final bool whatsappBusy;
  final bool emailBusy;
  final VoidCallback onPdf;
  final VoidCallback onWhatsApp;
  final VoidCallback onEmail;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (showPdf) ...[
          _ShareActionButton(
            label: pdfBusy ? 'PDF…' : 'PDF',
            icon: Icons.picture_as_pdf_outlined,
            enabled: enabled && !pdfBusy,
            onTap: onPdf,
          ),
          SizedBox(height: 10.h),
        ],
        _ShareActionButton(
          label: whatsappBusy ? 'WhatsApp…' : 'WhatsApp',
          icon: Icons.chat_outlined,
          enabled: enabled && !whatsappBusy,
          onTap: onWhatsApp,
        ),
        if (showEmail) ...[
          SizedBox(height: 10.h),
          _ShareActionButton(
            label: emailBusy ? 'Email…' : 'Email',
            icon: Icons.mail_outline,
            enabled: enabled && !emailBusy,
            onTap: onEmail,
          ),
        ],
      ],
    );
  }
}

class _ShareActionButton extends StatelessWidget {
  const _ShareActionButton({
    required this.label,
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GlassIcon(
          size: 18,
          padding: EdgeInsets.all(8.r),
          radius: 12.r,
          child: Icon(icon, size: 18.sp, color: AppColors.textSecondary),
        ),
        SizedBox(width: 8.w),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );

    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: IgnorePointer(
        ignoring: !enabled,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12.r),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 4.h),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _ProfileSection extends StatelessWidget {
  const _ProfileSection({
    required this.imagePath,
    required this.name,
    required this.size,
    this.imageDataUrl,
  });

  final String imagePath;
  final String name;
  final double size;

  /// Captured/analyzed face image as data URL (data:image/jpeg;base64,...). Shown when set.
  final String? imageDataUrl;

  Widget _buildFallbackImage() => Container(
    color: Colors.grey.shade300,
    child: Icon(Icons.person, size: 64.sp, color: Colors.grey),
  );

  @override
  Widget build(BuildContext context) {
    final borderWidth = 4.r;
    final radius = 20.r;
    final overlayHeight = (size * 0.58).clamp(56.0, 90.0);

    Widget imageWidget;
    if (imageDataUrl != null &&
        imageDataUrl!.startsWith('data:') &&
        imageDataUrl!.contains('base64,')) {
      try {
        final base64 = imageDataUrl!.split('base64,').last.trim();
        final bytes = base64Decode(base64);
        imageWidget = Image.memory(
          bytes,
          fit: BoxFit.cover,
          cacheWidth: 260,
          cacheHeight: 260,
          errorBuilder: (_, __, ___) => _buildFallbackImage(),
        );
      } catch (_) {
        imageWidget = Image.asset(
          imagePath,
          fit: BoxFit.cover,
          cacheWidth: 260,
          errorBuilder: (_, __, ___) => _buildFallbackImage(),
        );
      }
    } else {
      imageWidget = Image.asset(
        imagePath,
        fit: BoxFit.cover,
        cacheWidth: 260,
        errorBuilder: (_, __, ___) => _buildFallbackImage(),
      );
    }

    return Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          width: size,
          height: size,
          clipBehavior: Clip.hardEdge,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: AppColors.textSecondary,
              width: borderWidth,
            ),
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: AppColors.textSecondary,
              width: borderWidth,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              imageWidget,

              // Inner pink shadow/glow overlay (inside only)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  height: overlayHeight,
                  padding: EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        AppColors.primary.withValues(
                          alpha: 0.0,
                        ), // transparent top
                        AppColors.primary.withValues(alpha: 0.3), // mid
                        AppColors.primary.withValues(
                          alpha: 0.9,
                        ), // strong bottom
                      ],
                    ),
                  ),
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Text(
                      name,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: Theme.of(
                          context,
                        ).textTheme.bodyLarge?.fontSize,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DataCard extends StatelessWidget {
  const _DataCard({required this.session, this.aqiResult, this.skinAge});
  final SessionState session;
  final AqiResult? aqiResult;
  final num? skinAge;

  static const _iconColor = AppColors.textSecondary;

  @override
  Widget build(BuildContext context) {
    final isLandscape = AppLayout.isLandscape(context);
    final isMobile = AppLayout.isMobile(context);
    final itemsPerRow = isLandscape ? 4 : (isMobile ? 2 : 3);
    final itemGap = 12.0;
    final rowGap = 12.0;

    final tempStr = aqiResult?.temperature != null
        ? '${aqiResult!.temperature!.toStringAsFixed(1)}°C'
        : 'N/A';
    final aqiStr = aqiResult?.aqi != null
        ? aqiResult!.aqi!.toString()
        : (aqiResult?.category ?? 'N/A');
    final uvStr = aqiResult?.uvIndex != null
        ? aqiResult!.uvIndex!.toString()
        : 'N/A';
    final placeStr = aqiResult?.location ?? 'N/A';

    final items = <_DataItemData>[
      _DataItemData(
        'assets/images/summary/gender_icon.png',
        'Gender:',
        session.customerGender.isNotEmpty ? session.customerGender : 'N/A',
      ),
      _DataItemData(
        'assets/images/summary/SkinType_icon.png',
        'Skin Type:',
        session.customerSkinType.isNotEmpty ? session.customerSkinType : 'N/A',
      ),
      _DataItemData(
        'assets/images/summary/birth_Age_icon.png',
        'Birth Age:',
        session.customerAge.isNotEmpty ? session.customerAge : 'N/A',
      ),
      // Match React: only show Skin Age when backend returned it.
      if (skinAge != null && session.customerAge.isNotEmpty)
        _DataItemData(
          'assets/images/summary/Skin_Age_icon.png',
          'Skin Age:',
          skinAge!.toStringAsFixed(0),
        ),
      _DataItemData('assets/images/summary/temp_icon.png', 'Temp:', tempStr),
      _DataItemData('assets/images/summary/AQI_icon.png', 'AQI:', aqiStr),
      _DataItemData('assets/images/summary/UV_icon.png', 'UV:', uvStr),
      _DataItemData('assets/images/summary/place_icon.png', 'Place:', placeStr),
    ];

    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += itemsPerRow) {
      if (i > 0) rows.add(SizedBox(height: rowGap));
      final chunk = items.skip(i).take(itemsPerRow).toList();
      rows.add(
        Row(
          children: [
            for (var j = 0; j < itemsPerRow; j++) ...[
              if (j > 0) SizedBox(width: itemGap),
              if (j < chunk.length)
                _DataItem(
                  iconPath: chunk[j].iconPath,
                  label: chunk[j].label,
                  value: chunk[j].value,
                  iconColor: _iconColor,
                )
              else
                const Expanded(child: SizedBox.shrink()),
            ],
          ],
        ),
      );
    }

    return GlassSection(
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [SizedBox(height: 18), ...rows],
        ),
      ),
    );
  }
}

class _DataItemData {
  const _DataItemData(this.iconPath, this.label, this.value);
  final String iconPath;
  final String label;
  final String value;
}

class _DataItem extends StatelessWidget {
  const _DataItem({
    required this.iconPath,
    required this.label,
    required this.value,
    required this.iconColor,
  });

  final String iconPath;
  final String label;
  final String value;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GlassIcon(
            size: 22,
            padding: EdgeInsets.all(6),
            radius: 10.r,
            child: Image.asset(
              iconPath,
              fit: BoxFit.contain,
              color: iconColor,
              cacheWidth: 22,
              cacheHeight: 22,
              errorBuilder: (_, __, ___) =>
                  Icon(Icons.info_outline, size: 18.sp, color: iconColor),
            ),
          ),
          SizedBox(width: 8),
          Flexible(
            child: Text.rich(
              TextSpan(
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: iconColor),
                children: [
                  TextSpan(
                    text: label,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  TextSpan(
                    text: value,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _RoutineContent extends StatelessWidget {
  const _RoutineContent({
    required this.morningSteps,
    required this.eveningSteps,
  });

  final List<String> morningSteps;
  final List<String> eveningSteps;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SelectableGlassChipWithIcon(
              label: 'Morning',
              iconPath: 'assets/images/morning_icon.png',
              selected: false,
              onTap: () {},
              padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              radius: 8,
            ),
          ],
        ),
        SizedBox(height: 10),
        ...morningSteps.map(
          (s) => Padding(
            padding: EdgeInsets.only(left: 8, bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '• ',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
                Expanded(
                  child: Text(
                    s,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.textPrimary,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: 18),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SelectableGlassChipWithIcon(
              label: 'Evening',
              iconPath: 'assets/images/evening_icon.png',
              selected: false,
              padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              onTap: () {},
              radius: 8,
            ),
          ],
        ),
        SizedBox(height: 10),
        ...eveningSteps.map(
          (s) => Padding(
            padding: EdgeInsets.only(left: 8, bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '• ',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
                Expanded(
                  child: Text(
                    s,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.textPrimary,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SummaryCard extends StatefulWidget {
  const _SummaryCard({
    required this.skeletonMode,
    required this.showAiSummaryTab,
    required this.showAiRoutineTab,
    required this.summaryText,
    required this.skinGoals,
    required this.morningSteps,
    required this.eveningSteps,
    this.skinAge,
    this.concernItems = const [],
  });

  /// Shimmer skeleton for tab bodies while routine/config loads (chips stay real).
  final bool skeletonMode;

  /// Saloon: false when app-data `ai_generated_summary === 'no'`.
  final bool showAiSummaryTab;

  /// Saloon: false when app-data `ai_generated_routine === 'no'`.
  final bool showAiRoutineTab;
  final String summaryText;
  final List<String> skinGoals;
  final List<String> morningSteps;
  final List<String> eveningSteps;
  final num? skinAge;
  final List<ConcernItem> concernItems;

  @override
  State<_SummaryCard> createState() => _SummaryCardState();
}

class _SummaryCardState extends State<_SummaryCard> {
  int _selectedTab = 0;

  int get _concernsTabIndex {
    var i = 0;
    if (widget.showAiSummaryTab) i++;
    if (widget.showAiRoutineTab) i++;
    return i;
  }

  int? get _routineTabIndex {
    if (!widget.showAiRoutineTab) return null;
    return widget.showAiSummaryTab ? 1 : 0;
  }

  @override
  void didUpdateWidget(covariant _SummaryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final maxIdx = _concernsTabIndex;
    if (_selectedTab > maxIdx) {
      setState(() => _selectedTab = maxIdx);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GlassSection(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GlassSection(
            child: Row(
              children: [
                if (widget.showAiSummaryTab) ...[
                  Expanded(
                    child: SelectableGlassChip(
                      label: 'AI Summary',
                      selected: _selectedTab == 0,
                      onTap: () => setState(() => _selectedTab = 0),
                      minHeight: 44,
                      chipPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      chipRadius: 8,
                      fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
                    ),
                  ),
                  SizedBox(width: 10),
                ],
                if (widget.showAiRoutineTab) ...[
                  Expanded(
                    child: SelectableGlassChip(
                      label: 'AI Routine',
                      selected:
                          _routineTabIndex != null &&
                          _selectedTab == _routineTabIndex,
                      onTap: () => setState(() {
                        final i = _routineTabIndex;
                        if (i != null) _selectedTab = i;
                      }),
                      minHeight: 44,
                      chipPadding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      chipRadius: 8,
                      fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
                    ),
                  ),
                  SizedBox(width: 10),
                ],
                Expanded(
                  child: SelectableGlassChip(
                    label: 'Concerns',
                    selected: _selectedTab == _concernsTabIndex,
                    onTap: () => setState(() => _selectedTab = _concernsTabIndex),
                    minHeight: 44,
                    chipPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    chipRadius: 8,
                    fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 14),
          Skeletonizer(
            enabled: widget.skeletonMode,
            effect: ShimmerEffect(
              baseColor: AppColors.textSecondary.withValues(alpha: 0.14),
              highlightColor: AppColors.textSecondary.withValues(alpha: 0.32),
            ),
            ignorePointers: widget.skeletonMode,
            child: _summaryTabBody(context),
          ),
        ],
      ),
    );
  }

  Widget _summaryTabBody(BuildContext context) {
    if (widget.showAiSummaryTab && _selectedTab == 0) {
      return Text(
        widget.summaryText,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textPrimary,
              height: 1.4,
            ),
      );
    }
    final routIdx = _routineTabIndex;
    if (routIdx != null && _selectedTab == routIdx) {
      return _RoutineContent(
        morningSteps: widget.morningSteps,
        eveningSteps: widget.eveningSteps,
      );
    }
    if (_selectedTab == _concernsTabIndex && widget.concernItems.isNotEmpty) {
      return Wrap(
        spacing: 8.w,
        runSpacing: 8.h,
        children: widget.concernItems
            .map(
              (item) => ConcernChip(
                label: item.name,
                score: item.score,
                color: item.color,
                selected: false,
              ),
            )
            .toList(),
      );
    }
    if (_selectedTab == _concernsTabIndex && widget.skinGoals.isNotEmpty) {
      return Wrap(
        spacing: 8.w,
        runSpacing: 8.h,
        children: widget.skinGoals
            .map(
              (g) => ConcernChip(
                label: g,
                score: 0,
                color: Theme.of(context).colorScheme.primary,
              ),
            )
            .toList(),
      );
    }
    if (_selectedTab == _concernsTabIndex) {
      return Text(
        'No concerns selected.',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textPrimary,
              height: 1.4,
            ),
      );
    }
    return const SizedBox.shrink();
  }
}
