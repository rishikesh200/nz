import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;

import 'package:nyufaz/core/config/effective_api_base_url.dart';
import 'package:nyufaz/core/providers/session_provider.dart';
import 'package:nyufaz/core/providers/voice_guidance_provider.dart';
import 'package:nyufaz/core/services/voice_guidance_service.dart';
import 'package:nyufaz/features/face_analysis/providers/face_analysis_provider.dart';
import 'package:nyufaz/features/face_analysis/services/face_guidance_logic.dart';
import 'package:nyufaz/features/face_analysis/services/mediapipe_face_landmarker_android.dart';
import 'package:nyufaz/features/face_analysis/services/rotation_store.dart';
import 'package:nyufaz/features/face_analysis/services/skin_analysis_session_flow.dart';
import 'package:nyufaz/features/face_analysis/widgets/camera_controls/camera_controls_overlay.dart';
import 'package:nyufaz/features/face_analysis/widgets/scan/face_scan_analyzing_overlay.dart';
import 'package:nyufaz/features/session_app_data/models/skin_analysis_plan_flags.dart';
import 'package:nyufaz/features/session_app_data/providers/session_app_data_providers.dart';

// Capture order + UI state.
enum _CaptureStep { front, left, right, done }

class FaceScanScreen extends ConsumerStatefulWidget {
  const FaceScanScreen({super.key});

  @override
  ConsumerState<FaceScanScreen> createState() => _FaceScanScreenState();
}

class _FaceScanScreenState extends ConsumerState<FaceScanScreen> {
  static const _autoCaptureDelay = Duration(seconds: 3);
  static const _gracePeriod = Duration(milliseconds: 500);
  static const _countdownTick = Duration(milliseconds: 50);
  static const _lightingThrottleMs = 1000;

  final _bridge = MediapipeFaceLandmarkerAndroid();

  StreamSubscription<LandmarkerFrame?>? _bridgeSub;
  bool _faceDetected = false;
  bool _isCapturing = false;

  // Separate flags so the bridge restarts cleanly if the user retakes.
  bool _bridgeStarted = false;
  bool _platformViewReady = false;

  _CaptureStep _step = _CaptureStep.front;

  FaceGuidance _guidance = const FaceGuidance(
    statusColor: 'red',
    message: 'Position your face',
    isInsideFrame: false,
    isFaceNear: false,
    isFaceStraight: false,
    alignmentScore: 0,
    maxScore: 5,
    eyeDistanceNormalized: 0,
    eyeAngleDeg: 0,
  );

  String _lightingStatus = 'checking';
  String _lightingMessage = '';
  DateTime? _lastLightingCheckAt;
  bool _lightingInFlight = false;

  // Auto-capture timers.
  DateTime? _perfectAlignmentStart;
  Timer? _perfectAlignmentTimer;
  Timer? _graceTimer;
  Timer? _countdownTimer;
  Timer? _lightingTicker;
  double _smoothCountdown = 0.0;

  LandmarkerFrame? _lastFrame;
  Uint8List? _frontCroppedBytes;
  Uint8List? _leftCroppedBytes;
  Uint8List? _rightCroppedBytes;

  bool _isAnalyzing = false;
  String? _analysisErrorMessage;

  bool _previewEnabled = true;
  bool _voiceEnabled = true;
  bool _showCameraControls = false;
  DateTime? _lastHoldStillSpokenAt;
  bool _livePipelineStopped = false;
  late final VoiceGuidanceService _voiceSvc;
  final _rotationStore = RotationStore();

  // FIX: Skip lighting check flag (set false to re-enable).
  bool _skipLightingCheck = true;

  // ── Screen metrics ────────────────────────────────────────────────────────
  // Written by build() on every frame; read by the stream handler.
  // No setState needed — these are plain fields read asynchronously.
  double _screenWidthPx = 0;
  double _devicePixelRatio = 1;

  // ── Native guide overlay sync (throttled) ─────────────────────────────────
  int _lastGuideUpdateMs = 0;
  double _lastGuideSidePxSent = -1;
  String _lastGuideColorSent = '';

  // ─────────────────────────────────────────────────────────────────────────
  // Lifecycle
  // ─────────────────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _voiceSvc = ref.read(voiceGuidanceProvider);
    _voiceSvc.enabled = true;
    if (_skipLightingCheck) {
      _lightingStatus = 'good';
    }
    // Important for release builds: don't call into the native bridge until
    // the AndroidView has been created.
  }

  @override
  void dispose() {
    // Stop any pending voice when leaving the screen.
    unawaited(_voiceSvc.stop());
    unawaited(_stopLivePipeline());
    super.dispose();
  }

  Future<void> _stopLivePipeline() async {
    if (_livePipelineStopped) return;
    _livePipelineStopped = true;

    _perfectAlignmentStart = null;
    _perfectAlignmentTimer?.cancel();
    _perfectAlignmentTimer = null;
    _graceTimer?.cancel();
    _graceTimer = null;
    _countdownTimer?.cancel();
    _countdownTimer = null;
    _lightingTicker?.cancel();
    _lightingTicker = null;

    await _bridgeSub?.cancel();
    _bridgeSub = null;
    _bridgeStarted = false;
    _platformViewReady = false;

    // Make sure native camera/mediapipe resources are released before next run.
    await _bridge.dispose();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Bridge
  // ─────────────────────────────────────────────────────────────────────────

  void _startBridge() {
    _bridgeSub?.cancel();
    _bridgeSub = _bridge.framesNullable().listen(_onFrame);
  }

  /// Central frame handler — all guidance logic, timer logic, and the native
  /// overlay update live here. [build] has zero side effects.
  void _onFrame(LandmarkerFrame? frame) {
    if (!mounted) return;
    _lastFrame = frame;
    _faceDetected = frame != null;
    final screenWidthPx = _screenWidthPx > 0 ? _screenWidthPx : 1080.0;

    if (frame == null) {
      _resetCountdownIfNeeded(clearPerfectStart: true);
      final lightingOk = _lightingStatus == 'good';
      _updateGuidanceIfChanged(
        FaceGuidance(
          isInsideFrame: false,
          statusColor: lightingOk ? 'red' : 'orange',
          message: lightingOk
              ? 'Position your face'
              : (_lightingMessage.trim().isNotEmpty
                    ? _lightingMessage.trim()
                    : 'Move to a brighter area'),
          alignmentScore: 0,
          maxScore: 5,
          isFaceNear: false,
          isFaceStraight: false,
          eyeDistanceNormalized: 0,
          eyeAngleDeg: 0,
        ),
      );

      // Show the reticle even before a face is detected.
      _maybeUpdateNativeGuide(screenWidthPx: screenWidthPx);
      return;
    }

    final lightingOk = _lightingStatus == 'good';

    final ovalBounds = calculateGuideBounds(
      videoWidth: frame.imageWidth.toDouble(),
      videoHeight: frame.imageHeight.toDouble(),
      screenWidthPx: screenWidthPx,
    );

    final guidance = switch (_step) {
      _CaptureStep.left => calculateSideFaceGuidance(
        frame: frame,
        targetPose: CapturePose.left,
        lightingOk: lightingOk,
        lightingMessage: _lightingMessage,
      ),
      _CaptureStep.right => calculateSideFaceGuidance(
        frame: frame,
        targetPose: CapturePose.right,
        lightingOk: lightingOk,
        lightingMessage: _lightingMessage,
      ),
      _ => calculateFaceGuidance(
        frame: frame,
        ovalBounds: ovalBounds,
        lightingOk: lightingOk,
        lightingMessage: _lightingMessage,
        screenWidthPx: screenWidthPx,
        videoWidth: frame.imageWidth.toDouble(),
        videoHeight: frame.imageHeight.toDouble(),
      ),
    };

    // Only setState when something the UI actually shows has changed.
    _updateGuidanceIfChanged(guidance);

    // FIX (build side-effect removed): push guide data to native overlay HERE,
    // not inside build() / LayoutBuilder. This is safe — stream callbacks run
    // on the main isolate in Flutter.
    _maybeUpdateNativeGuide(screenWidthPx: screenWidthPx);

    // ── Auto-capture ───────────────────────────────────────────────────────
    final isLiveVideoActive = _previewEnabled && _step != _CaptureStep.done;
    final qualifies =
        guidance.isInsideFrame &&
        guidance.statusColor == 'green' &&
        guidance.isFaceNear &&
        guidance.isFaceStraight &&
        _faceDetected &&
        lightingOk &&
        !_isCapturing &&
        isLiveVideoActive;

    if (!qualifies) {
      if (_perfectAlignmentStart != null) {
        // If still straight, start a short grace period before cancelling.
        if (!guidance.isFaceStraight) {
          _cancelAlignmentTimers();
        } else {
          _startGraceTimer();
        }
      }
      return;
    }

    if (_perfectAlignmentStart == null) {
      _perfectAlignmentStart = DateTime.now();
      _startCountdownAndCaptureTimer();
    }
  }

  /// Only rebuilds the widget when the visible guidance fields actually change.
  /// For intermediate guidance updates (same color/message/booleans), updates
  /// [_guidance] in-place without triggering a rebuild.
  void _updateGuidanceIfChanged(FaceGuidance next) {
    if (next.statusColor == _guidance.statusColor &&
        next.message == _guidance.message &&
        next.isInsideFrame == _guidance.isInsideFrame &&
        next.isFaceNear == _guidance.isFaceNear &&
        next.isFaceStraight == _guidance.isFaceStraight) {
      _guidance = next; // silent update
      return;
    }
    // Instant voice like React: speak when message changes (debounced in service).
    if (next.message.trim().isNotEmpty &&
        next.message.trim() != _guidance.message.trim() &&
        _step != _CaptureStep.done &&
        !_isCapturing &&
        !_isAnalyzing) {
      unawaited(ref.read(voiceGuidanceProvider).maybeSpeak(next.message));
    }
    // Extra guard: during fast navigation, the element may become defunct
    // before `mounted` is fully flipped.
    if (mounted && !_livePipelineStopped) {
      setState(() => _guidance = next);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Native guide overlay (throttled, no side effects in build)
  // ─────────────────────────────────────────────────────────────────────────

  void _maybeUpdateNativeGuide({required double screenWidthPx}) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _lastGuideUpdateMs < 66) return; // ~15 fps max

    // In portrait mode: min(widthDp, heightDp) ≈ widthDp, so:
    // guideSidePx = widthDp * multiplier * dpr = screenWidthPx * multiplier
    final multiplier = _guideMultiplier(screenWidthPx);
    final guideSidePx = screenWidthPx * multiplier;

    if ((guideSidePx - _lastGuideSidePxSent).abs() < 0.5 &&
        _guidance.statusColor == _lastGuideColorSent) {
      return;
    }

    _lastGuideUpdateMs = nowMs;
    _lastGuideSidePxSent = guideSidePx;
    _lastGuideColorSent = _guidance.statusColor;

    try {
      unawaited(
        _bridge.updateGuide(
          guideSidePx: guideSidePx,
          statusColor: _guidance.statusColor,
        ),
      );
    } catch (_) {
      // Platform not ready yet — ignore.
    }
  }

  double _guideMultiplier(double screenWidthPx) {
    if (screenWidthPx < 768) return 0.70;
    if (screenWidthPx < 1024) return 0.68;
    if (screenWidthPx < 1440) return 0.66;
    return 0.65;
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Countdown & capture timers
  // ─────────────────────────────────────────────────────────────────────────

  void _resetCountdownIfNeeded({required bool clearPerfectStart}) {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    if (mounted && !_livePipelineStopped) {
      setState(() => _smoothCountdown = 0.0);
    }
    if (clearPerfectStart) {
      _perfectAlignmentStart = null;
      _perfectAlignmentTimer?.cancel();
      _perfectAlignmentTimer = null;
      _graceTimer?.cancel();
      _graceTimer = null;
    }
  }

  void _cancelAlignmentTimers() {
    _graceTimer?.cancel();
    _graceTimer = null;
    _perfectAlignmentStart = null;
    _perfectAlignmentTimer?.cancel();
    _perfectAlignmentTimer = null;
    _countdownTimer?.cancel();
    _countdownTimer = null;
    if (mounted && !_livePipelineStopped) {
      setState(() => _smoothCountdown = 0.0);
    }
  }

  void _startGraceTimer() {
    if (_graceTimer != null) return;
    _graceTimer = Timer(_gracePeriod, () {
      _perfectAlignmentStart = null;
      _graceTimer = null;
      _perfectAlignmentTimer?.cancel();
      _perfectAlignmentTimer = null;
      _countdownTimer?.cancel();
      _countdownTimer = null;
      if (mounted && !_livePipelineStopped) {
        setState(() => _smoothCountdown = 0.0);
      }
    });
  }

  void _startCountdownAndCaptureTimer() {
    if (_voiceEnabled) {
      final now = DateTime.now();
      final last = _lastHoldStillSpokenAt;
      if (last == null || now.difference(last).inSeconds >= 2) {
        _lastHoldStillSpokenAt = now;
        unawaited(ref.read(voiceGuidanceProvider).maybeSpeak('Hold still'));
      }
    }
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(_countdownTick, (_) {
      if (!mounted || _perfectAlignmentStart == null) {
        _countdownTimer?.cancel();
        _countdownTimer = null;
        return;
      }
      final elapsed = DateTime.now()
          .difference(_perfectAlignmentStart!)
          .inMilliseconds;
      final remaining = ((_autoCaptureDelay.inMilliseconds - elapsed) / 1000.0)
          .clamp(0.0, 3.0);
      if (!mounted || _livePipelineStopped) return;
      setState(() => _smoothCountdown = remaining);
    });

    _perfectAlignmentTimer?.cancel();
    _perfectAlignmentTimer = Timer(_autoCaptureDelay, () async {
      if (!mounted) return;
      _countdownTimer?.cancel();
      _countdownTimer = null;
      _perfectAlignmentTimer = null;
      _graceTimer?.cancel();
      _graceTimer = null;
      _perfectAlignmentStart = null;
      await _performCaptureForStep();
    });
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Capture
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _performCaptureForStep() async {
    if (_lastFrame == null || _isCapturing) return;
    if (_step == _CaptureStep.done) return;

    final planFlagsAsync = ref.read(skinAnalysisPlanFlagsProvider);
    final planFlags =
        planFlagsAsync.valueOrNull ?? SkinAnalysisPlanFlags.fromPlan(null);
    final enableSideCapture = planFlags.enableSideCapture;

    if (mounted && !_livePipelineStopped) {
      setState(() => _isCapturing = true);
    }
    try {
      if (_voiceEnabled) {
        unawaited(ref.read(voiceGuidanceProvider).speakNow('Capturing'));
      }
      // bridge.capture() now hits the instant-capture buffer on native side —
      // returns immediately with the pre-built bitmap, no shutter delay.
      final cap = await _bridge.capture();
      final Uint8List croppedBytes = cap.jpegBytes;

      if (_step == _CaptureStep.front) {
        _frontCroppedBytes = croppedBytes;
        _step = enableSideCapture ? _CaptureStep.left : _CaptureStep.done;
      } else if (_step == _CaptureStep.left) {
        _leftCroppedBytes = croppedBytes;
        _step = enableSideCapture ? _CaptureStep.right : _CaptureStep.done;
      } else if (_step == _CaptureStep.right) {
        _rightCroppedBytes = croppedBytes;
        _step = _CaptureStep.done;
      }

      // Reset timers between steps.
      _perfectAlignmentStart = null;
      _perfectAlignmentTimer?.cancel();
      _perfectAlignmentTimer = null;
      _graceTimer?.cancel();
      _graceTimer = null;
      _countdownTimer?.cancel();
      _countdownTimer = null;
      HapticFeedback.mediumImpact();
      if (mounted && !_livePipelineStopped) {
        setState(() => _smoothCountdown = 0.0);
      }
    } finally {
      if (mounted && !_livePipelineStopped) {
        setState(() => _isCapturing = false);
      }
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Lighting check
  // ─────────────────────────────────────────────────────────────────────────

  void _startLightingTicker() {
    _lightingTicker?.cancel();
    if (_skipLightingCheck) return;
    _lightingTicker = Timer.periodic(const Duration(milliseconds: 350), (_) {
      if (_step == _CaptureStep.done || _isCapturing || !_faceDetected) return;
      if (_lightingInFlight) return;
      final last = _lastLightingCheckAt;
      if (last != null &&
          DateTime.now().difference(last).inMilliseconds <
              _lightingThrottleMs) {
        return;
      }
      _lastLightingCheckAt = DateTime.now();
      unawaited(_checkLighting());
    });
  }

  Future<void> _checkLighting() async {
    if (!mounted || _skipLightingCheck) return;
    if (_lightingInFlight) return;
    if (!_platformViewReady || !_bridgeStarted) return;
    _lightingInFlight = true;
    try {
      final cap = await _bridge.capture();
      final ok = await _checkLightingRemote(bytes: cap.jpegBytes);
      if (!mounted || _livePipelineStopped) return;
      setState(() => _lightingStatus = ok ? 'good' : 'poor');
    } catch (_) {
      if (!mounted) return;
      if (_livePipelineStopped) return;
      setState(() {
        _lightingStatus = 'poor';
        _lightingMessage = '';
      });
    } finally {
      _lightingInFlight = false;
    }
  }

  Future<bool> _checkLightingRemote({required Uint8List bytes}) async {
    try {
      if (bytes.isEmpty) return false;
      final baseUrl = effectiveFaceAnalysisBaseUrl.replaceAll(
        RegExp(r'/$'),
        '',
      );
      final uri = Uri.parse('$baseUrl/api/check-lighting');
      final sessionId = ref.read(sessionProvider).skinAnalysisSessionId.trim();
      final profileMode =
          _step == _CaptureStep.left || _step == _CaptureStep.right;
      final base64Data = await compute(_base64EncodeIsolate, bytes);
      final body = jsonEncode(<String, dynamic>{
        'image': 'data:image/jpeg;base64,$base64Data',
        if (sessionId.isNotEmpty) 'session_id': sessionId,
        'profile_mode': profileMode,
      });
      final response = await http
          .post(uri, headers: {'Content-Type': 'application/json'}, body: body)
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return false;
      final decoded = jsonDecode(response.body);
      final map = decoded is Map ? Map<String, dynamic>.from(decoded) : null;
      return map?['lighting_ok'] == true;
    } catch (_) {
      return false;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Flow control
  // ─────────────────────────────────────────────────────────────────────────

  void _resetFlow() {
    // Cancel all timers first (no setState needed for them).
    _perfectAlignmentStart = null;
    _perfectAlignmentTimer?.cancel();
    _perfectAlignmentTimer = null;
    _graceTimer?.cancel();
    _graceTimer = null;
    _countdownTimer?.cancel();
    _countdownTimer = null;

    // FIX: restart the bridge when AndroidView is recreated after retake.
    _bridgeSub?.cancel();
    _bridgeSub = null;
    _bridgeStarted = false;
    _platformViewReady = false;
    _livePipelineStopped = false;

    if (mounted && !_livePipelineStopped) {
      setState(() {
        _step = _CaptureStep.front;
        _frontCroppedBytes = null;
        _leftCroppedBytes = null;
        _rightCroppedBytes = null;
        _analysisErrorMessage = null;
        _isAnalyzing = false;
        _smoothCountdown = 0.0;
        _lightingStatus = _skipLightingCheck ? 'good' : 'checking';
        _lightingMessage = '';
        _faceDetected = false;
      });
    }

    // Clear side captures for result view.
    ref.read(sideCapturesForResultProvider.notifier).state = const {};
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Analysis
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _startAnalysis() async {
    if (_isAnalyzing) return;
    if (_frontCroppedBytes == null) return;

    setState(() {
      _isAnalyzing = true;
      _analysisErrorMessage = null;
    });

    // Current capture path uses the front camera and displays mirrored imagery.
    // Keep this as "what the UI shows" rather than "what was uploaded".
    ref.read(isDisplayMirroredProvider.notifier).state = true;

    // Let the analyzing overlay paint before starting any heavy work
    // (encode/network/route transition).
    await Future<void>.delayed(Duration.zero);
    await WidgetsBinding.instance.endOfFrame;

    // Important on lower-memory devices: stop camera pipeline before heavy API
    // work and route transition, so native resources do not linger to next run.
    await _stopLivePipeline();

    final client = ref.read(faceAnalysisApiClientProvider);
    final session = ref.read(sessionProvider);
    final age = int.tryParse(session.customerAge.trim()) ?? 25;
    final skinType = session.customerSkinType.trim();

    try {
      final backendSid = await ensurePersistedSkinAnalysisSession(ref);
      final allowedSet = await ref.read(allowedConditionsProvider.future);
      final planFlags = await ref.read(skinAnalysisPlanFlagsProvider.future);

      // Base64 encoding can be expensive (and occasionally trigger ANR if done
      // on the UI isolate). Offload to background isolates.
      final futures = await Future.wait<String?>([
        compute(_base64EncodeIsolate, _frontCroppedBytes!),
        _leftCroppedBytes == null
            ? Future<String?>.value(null)
            : compute(_base64EncodeIsolate, _leftCroppedBytes!),
        _rightCroppedBytes == null
            ? Future<String?>.value(null)
            : compute(_base64EncodeIsolate, _rightCroppedBytes!),
      ]);
      final frontDataUrl = 'data:image/jpeg;base64,${futures[0] ?? ''}';
      final leftDataUrl = futures[1] == null
          ? null
          : 'data:image/jpeg;base64,${futures[1]}';
      final rightDataUrl = futures[2] == null
          ? null
          : 'data:image/jpeg;base64,${futures[2]}';

      final result = await client.detectSkinWithSideCaptures(
        frontImageDataUrl: frontDataUrl,
        leftImageDataUrl: leftDataUrl,
        rightImageDataUrl: rightDataUrl,
        age: age,
        sessionId: backendSid,
        appSessionToken: session.appSessionToken.trim().isEmpty
            ? null
            : session.appSessionToken.trim(),
        skinType: skinType.isEmpty ? null : skinType,
        allowedConditions: allowedSet == null ? null : allowedSet.toList(),
        useOllamaForDescriptions: planFlags.enableOllamaDescriptions,
      );

      syncSkinSessionFromDetectResult(ref, result);

      final canonicalSid = result.sessionId ?? backendSid;
      await client.saveAnalysis(
        sessionId: canonicalSid,
        faceResult: result,
        name: session.customerName,
        mobileNumber: session.customerPhone.trim().isEmpty
            ? null
            : session.customerPhone.trim(),
        email: session.customerEmail.trim().isEmpty
            ? null
            : session.customerEmail.trim(),
        gender: session.customerGender.trim().isEmpty
            ? null
            : session.customerGender.trim(),
        skinType: skinType.trim().isEmpty ? null : skinType.trim(),
        age: age,
        appSessionToken: session.appSessionToken.trim().isEmpty
            ? null
            : session.appSessionToken.trim(),
      );

      ref.read(faceAnalysisResultProvider.notifier).setResult(result);
      ref.read(capturedImageForSummaryProvider.notifier).state = frontDataUrl;
      ref.read(sideCapturesForResultProvider.notifier).state =
          <String, String?>{'left': leftDataUrl, 'right': rightDataUrl};

      if (!mounted) return;
      setState(() {
        _isAnalyzing = false;
        // Release local in-memory JPEG buffers as soon as result is persisted.
        _lastFrame = null;
        _frontCroppedBytes = null;
        _leftCroppedBytes = null;
        _rightCroppedBytes = null;
      });
      context.go('/face-analysis-result');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isAnalyzing = false;
        _analysisErrorMessage = 'Analysis failed. Please retake.';
      });
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Build
  // ─────────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // Cache screen metrics so the stream handler can use them without context.
    // These are plain field writes — no setState, no side effects.
    _devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
    final screenSize = MediaQuery.sizeOf(context);
    _screenWidthPx = screenSize.width * _devicePixelRatio;
    if (_step == _CaptureStep.done) {
      return FaceScanAnalyzingOverlay(
        imageBytes: _frontCroppedBytes,
        leftImageBytes: _leftCroppedBytes,
        rightImageBytes: _rightCroppedBytes,
        isAnalyzing: _isAnalyzing,
        errorMessage: _analysisErrorMessage,
        onProceed: _startAnalysis,
        onRetake: _resetFlow,
      );
    }

    final planFlagsAsync = ref.watch(skinAnalysisPlanFlagsProvider);
    final showSideCapture =
        planFlagsAsync.valueOrNull?.enableSideCapture ?? true;
    final guideBoxTop = ((screenSize.height - (screenSize.width * 0.70)) / 2)
        .clamp(80.0, screenSize.height - 200.0);
    final indicatorsTop = (guideBoxTop - 150.h).clamp(24.0, guideBoxTop - 12.0);
    final headTurnDirection = _step == _CaptureStep.left
        ? HeadTurnDirection.right
        : _step == _CaptureStep.right
        ? HeadTurnDirection.left
        : null;

    return Stack(
      fit: StackFit.expand,
      children: [
        AndroidView(
          viewType: 'face_landmarker_camera_view',
          onPlatformViewCreated: (_) {
            // FIX: start bridge once (and restart after retake).
            _platformViewReady = true;
            if (!_bridgeStarted) {
              _bridgeStarted = true;
              _startBridge();
              _startLightingTicker();
            }
          },
        ),

        // FIX: no LayoutBuilder with platform-channel calls here.
        // The guide overlay size/color is pushed from _onFrame() instead.
        Positioned(
          top: indicatorsTop,
          left: 12.w,
          right: 12.w,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _GuideChecklist(
                  statusColor: _guidance.statusColor,
                  message: _guidance.message,
                  lightingOk: _lightingStatus == 'good',
                  faceDetected: _faceDetected,
                  faceStraight: _guidance.isFaceStraight,
                  countdownSeconds: _smoothCountdown > 0
                      ? _smoothCountdown
                      : null,
                ),
                SizedBox(height: 6.h),
                _CaptureProgressInline(
                  step: _step,
                  frontCaptured: _frontCroppedBytes != null,
                  leftCaptured: _leftCroppedBytes != null,
                  rightCaptured: _rightCroppedBytes != null,
                  showSideCapture: showSideCapture,
                ),
              ],
            ),
          ),
        ),

        if (headTurnDirection != null)
          Positioned.fill(
            child: IgnorePointer(
              child: Align(
                alignment: Alignment.center,
                child: Transform.translate(
                  offset: Offset(0, 18.h),
                  child: _HeadTurnArrowCue(direction: headTurnDirection),
                ),
              ),
            ),
          ),

        Positioned(
          top: 24.h,
          right: 16.w,
          child: SafeArea(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () async {
                  final next = !_voiceEnabled;
                  setState(() => _voiceEnabled = next);
                  final voice = ref.read(voiceGuidanceProvider);
                  voice.enabled = next;
                  if (!next) {
                    await voice.stop();
                  } else {
                    unawaited(voice.maybeSpeak(_guidance.message));
                  }
                },
                borderRadius: BorderRadius.circular(14.r),
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 10.w,
                    vertical: 8.h,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black54.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(14.r),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _voiceEnabled
                            ? Icons.volume_up_rounded
                            : Icons.volume_off_rounded,
                        color: _voiceEnabled
                            ? const Color(0xFF1BFFB0)
                            : Colors.white70,
                        size: 18.r,
                      ),
                      SizedBox(width: 6.w),
                      Text(
                        _voiceEnabled ? 'Voice On' : 'Voice Off',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),

        Positioned(
          top: 24.h,
          right: 16.w + 124.w,
          child: SafeArea(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => setState(
                  () => _showCameraControls = !_showCameraControls,
                ),
                borderRadius: BorderRadius.circular(14.r),
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
                  decoration: BoxDecoration(
                    color: Colors.black54.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(14.r),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Icon(
                    Icons.photo_camera_rounded,
                    color: _showCameraControls
                        ? const Color(0xFF1BFFB0)
                        : Colors.white70,
                    size: 18.r,
                  ),
                ),
              ),
            ),
          ),
        ),

        if (_showCameraControls)
          CameraControlsOverlay(
            bridge: _bridge,
            rotationStore: _rotationStore,
            onClose: () => setState(() => _showCameraControls = false),
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Widgets
// ─────────────────────────────────────────────────────────────────────────────

class _GuideChecklist extends StatelessWidget {
  const _GuideChecklist({
    required this.statusColor,
    required this.message,
    required this.lightingOk,
    required this.faceDetected,
    required this.faceStraight,
    this.countdownSeconds,
  });

  final String statusColor;
  final String message;
  final bool lightingOk;
  final bool faceDetected;
  final bool faceStraight;
  final double? countdownSeconds;

  @override
  Widget build(BuildContext context) {
    final accent = switch (statusColor) {
      'green' => const Color(0xFF1BFFB0),
      'yellow' => const Color(0xFFFFD166),
      'orange' => const Color(0xFFFF8A3D),
      _ => const Color(0xFFFF5A5F),
    };

    final showCountdown =
        statusColor == 'green' &&
        countdownSeconds != null &&
        countdownSeconds! > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (showCountdown)
          Container(
            padding: EdgeInsets.symmetric(horizontal: 18.w, vertical: 10.h),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16.r),
              border: Border.all(
                color: accent.withValues(alpha: 0.55),
                width: 1.5,
              ),
            ),
            child: Text(
              '${countdownSeconds!.ceil()}',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: accent,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        SizedBox(height: 10.h),
        Container(
          padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
          decoration: BoxDecoration(
            color: Colors.black54.withValues(alpha: 0.28),
            borderRadius: BorderRadius.circular(18.r),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(height: 10.h),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8.w,
                runSpacing: 6.h,
                children: [
                  _ChecklistPill(ok: lightingOk, label: 'Good Lighting'),
                  _ChecklistPill(ok: faceDetected, label: 'Face Detected'),
                  _ChecklistPill(ok: faceStraight, label: 'Straight Face'),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

enum HeadTurnDirection { left, right }

class _CaptureProgressInline extends StatelessWidget {
  const _CaptureProgressInline({
    required this.step,
    required this.frontCaptured,
    required this.leftCaptured,
    required this.rightCaptured,
    required this.showSideCapture,
  });

  final _CaptureStep step;
  final bool frontCaptured;
  final bool leftCaptured;
  final bool rightCaptured;
  final bool showSideCapture;

  @override
  Widget build(BuildContext context) {
    final frontDone = frontCaptured || step != _CaptureStep.front;
    final leftDone =
        leftCaptured || step == _CaptureStep.right || step == _CaptureStep.done;
    final rightDone = rightCaptured || step == _CaptureStep.done;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
      decoration: BoxDecoration(
        color: Colors.black54.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ProgressLabel(index: 1, label: 'Front', done: frontDone),
          if (showSideCapture) ...[
            SizedBox(width: 10.w),
            _ProgressLabel(index: 2, label: 'Left', done: leftDone),
            SizedBox(width: 10.w),
            _ProgressLabel(index: 3, label: 'Right', done: rightDone),
          ],
        ],
      ),
    );
  }
}

class _ProgressLabel extends StatelessWidget {
  const _ProgressLabel({
    required this.index,
    required this.label,
    required this.done,
  });

  final int index;
  final String label;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final color = done ? const Color(0xFF22C55E) : Colors.white;
    return Text(
      done ? '✓ $label' : '$index $label',
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: color,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _HeadTurnArrowCue extends StatefulWidget {
  const _HeadTurnArrowCue({required this.direction});

  final HeadTurnDirection direction;

  @override
  State<_HeadTurnArrowCue> createState() => _HeadTurnArrowCueState();
}

class _HeadTurnArrowCueState extends State<_HeadTurnArrowCue>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final t = (_controller.value + (i * 0.12)) % 1.0;
            final wave = (t <= 0.5 ? t * 2 : (1 - t) * 2);
            final offsetX =
                (widget.direction == HeadTurnDirection.right ? 7.0 : -7.0) *
                wave;
            final opacity = 0.45 + (0.55 * wave);

            return Transform.translate(
              offset: Offset(offsetX, 0),
              child: Opacity(
                opacity: opacity.clamp(0.0, 1.0),
                child: Icon(
                  widget.direction == HeadTurnDirection.right
                      ? Icons.chevron_right_rounded
                      : Icons.chevron_left_rounded,
                  color: Colors.white,
                  size: 30.r,
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

class _ChecklistPill extends StatelessWidget {
  const _ChecklistPill({required this.ok, required this.label});
  final bool ok;
  final String label;

  @override
  Widget build(BuildContext context) {
    final color = ok ? const Color(0xFF22C55E) : Colors.white70;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
      decoration: BoxDecoration(
        color: ok
            ? const Color(0xFF22C55E).withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999.r),
        border: Border.all(
          color: ok
              ? const Color(0xFF22C55E).withValues(alpha: 0.65)
              : Colors.white.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            ok ? Icons.check_circle : Icons.circle_outlined,
            size: 14.r,
            color: color,
          ),
          SizedBox(width: 6.w),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: color,
              fontWeight: ok ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Isolate helpers
// ─────────────────────────────────────────────────────────────────────────────

String _base64EncodeIsolate(Uint8List bytes) => base64Encode(bytes);
