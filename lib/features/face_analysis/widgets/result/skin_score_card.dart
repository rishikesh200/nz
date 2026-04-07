import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:geolocator/geolocator.dart';

import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/core/theme/app_gradients.dart';
import 'package:nyufaz/core/widgets/common/glass_surface.dart';
import 'package:nyufaz/features/face_analysis/models/aqi_result.dart';
import 'package:nyufaz/features/face_analysis/models/face_analysis_result.dart';
import 'package:nyufaz/features/face_analysis/providers/face_analysis_provider.dart';

class SkinScoreCard extends ConsumerStatefulWidget {
  const SkinScoreCard({
    super.key,
    required this.score,
    required this.isVisible,
  });

  final SkinScoreResult score;
  final bool isVisible;

  @override
  ConsumerState<SkinScoreCard> createState() => _SkinScoreCardState();
}

class _SkinScoreCardState extends ConsumerState<SkinScoreCard>
    with TickerProviderStateMixin {
  late final AnimationController _arcController;
  late final AnimationController _aqiController;
  late final Animation<double> _arcAnim;
  late final Animation<double> _aqiAnim;

  AqiResult? _aqiResult;

  /// True until the first AQI attempt finishes (shows skeleton immediately).
  bool _aqiLoading = true;
  String? _aqiError;
  int _aqiFetchGeneration = 0;
  ProviderSubscription<AqiResult?>? _aqiSub;
  bool _didPromptOnVisible = false;

  @override
  void initState() {
    super.initState();
    _arcController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _aqiController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
    _arcAnim = CurvedAnimation(
      parent: _arcController,
      curve: Curves.easeOutCubic,
    );
    _aqiAnim = CurvedAnimation(parent: _aqiController, curve: Curves.easeOut);
    _arcController.forward();

    // Show any already-fetched AQI immediately (e.g. fetched in Summary).
    final existing = ref.read(latestAqiResultProvider);
    if (existing != null) {
      _aqiResult = existing;
      _aqiLoading = false;
      _aqiError = null;
      _aqiController.forward(from: 0);
    }

    // Keep in sync if Summary (or elsewhere) updates the cached AQI.
    _aqiSub = ref.listenManual<AqiResult?>(latestAqiResultProvider, (
      prev,
      next,
    ) {
      if (!mounted) return;
      if (next == null) return;
      setState(() {
        _aqiResult = next;
        _aqiLoading = false;
        _aqiError = null;
      });
      _aqiController.forward(from: 0);
    });

    // AQI fetch can trigger permissions + location calls; keep it out of the
    // critical "first result open" path.
    _scheduleIdleAqiFetch();
  }

  @override
  void didUpdateWidget(covariant SkinScoreCard oldWidget) {
    super.didUpdateWidget(oldWidget);

    final becameVisible = !oldWidget.isVisible && widget.isVisible;
    if (becameVisible) {
      _maybePromptAndFetchOnScoreTabOpen();
    }
  }

  @override
  void dispose() {
    _aqiFetchGeneration++;
    _aqiSub?.close();
    _arcController.dispose();
    _aqiController.dispose();
    super.dispose();
  }

  void _maybePromptAndFetchOnScoreTabOpen() {
    if (_didPromptOnVisible) return;
    _didPromptOnVisible = true;

    // If we already have AQI (cached), don't interrupt the user with a prompt.
    if (_aqiResult != null) return;

    // Prompt only when Score tab is opened (user intent), and after a short
    // delay so the tab switch animation stays smooth.
    _aqiFetchGeneration++;
    final gen = _aqiFetchGeneration;
    () async {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!mounted || gen != _aqiFetchGeneration) return;
      await _fetchAqi(allowPermissionPrompt: true);
    }();
  }

  void _scheduleIdleAqiFetch() {
    _aqiFetchGeneration++;
    final gen = _aqiFetchGeneration;
    SchedulerBinding.instance.scheduleTask<void>(() async {
      if (!mounted || gen != _aqiFetchGeneration) return;
      // Let the result screen finish its entry + first interactions.
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      if (!mounted || gen != _aqiFetchGeneration) return;
      await _fetchAqi(allowPermissionPrompt: false);
    }, Priority.idle);
  }

  Future<void> _fetchAqi({required bool allowPermissionPrompt}) async {
    if (!mounted) return;
    final client = ref.read(faceAnalysisApiClientProvider);
    if (mounted) {
      setState(() {
        _aqiLoading = true;
        _aqiError = null;
      });
    }
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (allowPermissionPrompt) {
          permission = await Geolocator.requestPermission();
        }
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() {
            _aqiLoading = false;
            _aqiError = permission == LocationPermission.deniedForever
                ? 'Location is blocked for this app. Open Settings → Apps → Nyufaz → Permissions and allow Location.'
                : 'Enable Location (in Summary) to load air quality and UV.';
          });
        }
        return;
      }

      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          setState(() {
            _aqiLoading = false;
            _aqiError =
                'Turn on device location (GPS) to load air quality for your area.';
          });
        }
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 10),
        ),
      );
      final result = await client.getAqi(position.latitude, position.longitude);
      if (mounted) {
        setState(() {
          _aqiResult = result;
          _aqiLoading = false;
          _aqiError = result == null
              ? 'Could not load air quality. Check your connection and API key, then try again.'
              : null;
        });
        if (result != null) {
          ref.read(latestAqiResultProvider.notifier).state = result;
        }
        if (result != null) _aqiController.forward(from: 0);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[SkinScoreCard AQI] $e');
      if (mounted) {
        setState(() {
          _aqiLoading = false;
          _aqiError =
              'Could not load air quality. Check your connection and try again.';
        });
      }
    }
  }

  // ── Score helpers ──────────────────────────────────────────────────────────

  static String _scoreLabel(double s) {
    if (s <= 39) return 'Poor';
    if (s <= 59) return 'Fair';
    if (s <= 74) return 'Moderate';
    if (s <= 89) return 'Good';
    return 'Excellent';
  }

  static Color _scoreColor(double s) {
    if (s <= 39) return AppColors.accentRed;
    if (s <= 59) return AppColors.accentOrange;
    if (s <= 74) return AppColors.accentYellow;
    if (s <= 89) return const Color(0xFF84cc16);
    return AppColors.accentGreen;
  }

  // ── AQI helpers ────────────────────────────────────────────────────────────

  static Color _aqiColor(num v) {
    if (v <= 50) return AppColors.accentGreen;
    if (v <= 100) return AppColors.accentYellow;
    if (v <= 150) return AppColors.accentOrange;
    if (v <= 200) return AppColors.accentRed;
    return const Color(0xFF9B59B6);
  }

  static String _aqiLabel(num v) {
    if (v <= 50) return 'Good';
    if (v <= 100) return 'Moderate';
    if (v <= 150) return 'Sensitive';
    if (v <= 200) return 'Unhealthy';
    return 'Very Bad';
  }

  static Color _uvColor(num v) {
    if (v <= 2) return AppColors.accentGreen;
    if (v <= 5) return AppColors.accentYellow;
    if (v <= 7) return AppColors.accentOrange;
    return AppColors.accentRed;
  }

  static String _uvLabel(num v) {
    if (v <= 2) return 'Low';
    if (v <= 5) return 'Moderate';
    if (v <= 7) return 'High';
    return 'Very High';
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final s = widget.score.finalSkinScore;
    final grade = widget.score.grade ?? '—';
    final scoreColor = _scoreColor(s);
    final label = _scoreLabel(s);

    return AnimatedSize(
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildScoreSection(context, s, grade, scoreColor, label),
          if (_aqiLoading) ...[
            SizedBox(height: 10.h),
            _buildAqiSkeleton(context),
          ] else if (_aqiResult != null) ...[
            SizedBox(height: 10.h),
            FadeTransition(
              opacity: _aqiAnim,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.18),
                  end: Offset.zero,
                ).animate(_aqiAnim),
                child: _buildAqiSection(context, _aqiResult!),
              ),
            ),
          ] else if (_aqiError != null) ...[
            SizedBox(height: 10.h),
            _buildAqiError(context),
          ],
        ],
      ),
    );
  }

  // ── Score section ──────────────────────────────────────────────────────────

  Widget _buildScoreSection(
    BuildContext context,
    double s,
    String grade,
    Color scoreColor,
    String label,
  ) {
    return Container(
      padding: EdgeInsets.fromLTRB(20.w, 16.h, 20.w, 20.h),
      decoration: BoxDecoration(
        gradient: AppGradients.button,
        borderRadius: BorderRadius.circular(20.r),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Skin Score',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.8,
                ),
              ),
              if (grade.isNotEmpty && grade != '—')
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 10.w,
                    vertical: 3.h,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(8.r),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    'Grade  $grade',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: 16.h),
          AnimatedBuilder(
            animation: _arcAnim,
            builder: (_, __) {
              final displayed = (s * _arcAnim.value).roundToDouble();
              return Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 140.r,
                    height: 140.r,
                    child: CustomPaint(
                      painter: _ScoreArcPainter(
                        progress: _arcAnim.value * (s / 100),
                        scoreColor: scoreColor,
                        trackColor: Colors.white.withValues(alpha: 0.15),
                      ),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${displayed.toInt()}',
                        style: TextStyle(
                          fontSize: 38.sp,
                          fontWeight: FontWeight.w900,
                          color: scoreColor,
                          height: 1.0,
                        ),
                      ),
                      Text(
                        '/ 100',
                        style: TextStyle(
                          fontSize: 11.sp,
                          color: Colors.white.withValues(alpha: 0.55),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
          SizedBox(height: 10.h),
          Container(
            padding: EdgeInsets.symmetric(horizontal: 18.w, vertical: 5.h),
            decoration: BoxDecoration(
              color: scoreColor.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(20.r),
              border: Border.all(color: scoreColor.withValues(alpha: 0.45)),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: scoreColor,
                fontSize: 13.sp,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── AQI skeleton ───────────────────────────────────────────────────────────

  Widget _buildAqiError(BuildContext context) {
    return GlassSurface(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
      radius: 16.r,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.air_rounded,
                size: 18.sp,
                color: AppColors.textPrimary.withValues(alpha: 0.45),
              ),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(
                  'Air quality',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 8.h),
          Text(
            _aqiError!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.textPrimary.withValues(alpha: 0.75),
            ),
          ),
          SizedBox(height: 10.h),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => _fetchAqi(allowPermissionPrompt: true),
              child: const Text('Retry'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAqiSkeleton(BuildContext context) {
    return GlassSurface(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
      radius: 16.r,
      child: Row(
        children: [
          SizedBox(
            width: 14.r,
            height: 14.r,
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
              color: AppColors.accent.withValues(alpha: 0.5),
            ),
          ),
          SizedBox(width: 10.w),
          Text(
            'Fetching air quality…',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.textPrimary.withValues(alpha: 0.5),
            ),
          ),
        ],
      ),
    );
  }

  // ── AQI section ────────────────────────────────────────────────────────────

  Widget _buildAqiSection(BuildContext context, AqiResult aqi) {
    return GlassSurface(
      padding: EdgeInsets.all(14.w),
      radius: 16.r,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.location_on_rounded,
                size: 13.sp,
                color: AppColors.accent,
              ),
              SizedBox(width: 4.w),
              Expanded(
                child: Text(
                  aqi.location ?? 'Current Location',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                'Air Quality',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.textPrimary.withValues(alpha: 0.45),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          SizedBox(height: 10.h),
          Row(
            children: [
              if (aqi.aqi != null) ...[
                Expanded(
                  child: _tile(
                    context: context,
                    icon: Icons.air_rounded,
                    label: 'AQI',
                    value: aqi.aqi!.round().toString(),
                    sub: aqi.category?.isNotEmpty == true
                        ? aqi.category!
                        : _aqiLabel(aqi.aqi!),
                    color: _aqiColor(aqi.aqi!),
                  ),
                ),
                SizedBox(width: 8.w),
              ],
              if (aqi.uvIndex != null) ...[
                Expanded(
                  child: _tile(
                    context: context,
                    icon: Icons.wb_sunny_rounded,
                    label: 'UV Index',
                    value: aqi.uvIndex!.toStringAsFixed(1),
                    sub: _uvLabel(aqi.uvIndex!),
                    color: _uvColor(aqi.uvIndex!),
                  ),
                ),
                SizedBox(width: 8.w),
              ],
              if (aqi.temperature != null)
                Expanded(
                  child: _tile(
                    context: context,
                    icon: Icons.thermostat_rounded,
                    label: 'Temp',
                    value: '${aqi.temperature!.round()}°C',
                    sub: 'Celsius',
                    color: AppColors.accentTeal,
                  ),
                ),
            ],
          ),
          if (aqi.aqi == null &&
              aqi.uvIndex == null &&
              aqi.temperature == null) ...[
            SizedBox(height: 8.h),
            Text(
              'No AQI, UV, or temperature values were returned.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textPrimary.withValues(alpha: 0.6),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tile({
    required BuildContext context,
    required IconData icon,
    required String label,
    required String value,
    required String sub,
    required Color color,
  }) {
    final labelColor = AppColors.textPrimary.withValues(alpha: 0.55);
    return GlassSurface(
      padding: EdgeInsets.symmetric(vertical: 10.h, horizontal: 10.w),
      radius: 14.r,
      // Make the glass background more “white” so the cards stand out.
      startWhiteAlpha: 0.60,
      endWhiteAlpha: 0.32,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Icon badge + small label.
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 32.w,
                height: 32.w,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: color.withValues(alpha: 0.35),
                    width: 1,
                  ),
                ),
                child: Icon(icon, size: 16.sp, color: color),
              ),
              SizedBox(width: 8.w),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.sp,
                  color: labelColor,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
            ],
          ),
          SizedBox(height: 8.h),
          // Main value.
          Text(
            value,
            style: TextStyle(
              fontSize: 22.sp,
              fontWeight: FontWeight.w900,
              color: color,
              height: 1.0,
            ),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 6.h),
          // Category / unit pill.
          Container(
            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12.r),
              border: Border.all(
                color: color.withValues(alpha: 0.28),
                width: 1,
              ),
            ),
            child: Text(
              sub,
              style: TextStyle(
                fontSize: 12.sp,
                color: color,
                fontWeight: FontWeight.w700,
                height: 1.15,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Arc painter ────────────────────────────────────────────────────────────────

class _ScoreArcPainter extends CustomPainter {
  _ScoreArcPainter({
    required this.progress,
    required this.scoreColor,
    required this.trackColor,
  });

  final double progress;
  final Color scoreColor;
  final Color trackColor;

  static const double _startAngle = pi * 0.75;
  static const double _sweepTotal = pi * 1.5;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final radius = (size.shortestSide / 2) - 8;
    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: radius);
    const sw = 10.0;

    canvas.drawArc(
      rect,
      _startAngle,
      _sweepTotal,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = sw
        ..strokeCap = StrokeCap.round
        ..color = trackColor,
    );

    if (progress <= 0) return;

    final sweep = _sweepTotal * progress;

    // soft glow ring
    canvas.drawArc(
      rect,
      _startAngle,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = sw + 8
        ..strokeCap = StrokeCap.round
        ..color = scoreColor.withValues(alpha: 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );

    // main arc
    canvas.drawArc(
      rect,
      _startAngle,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = sw
        ..strokeCap = StrokeCap.round
        ..color = scoreColor,
    );

    // tip dot
    final tipAngle = _startAngle + sweep;
    final tipX = cx + radius * cos(tipAngle);
    final tipY = cy + radius * sin(tipAngle);
    canvas.drawCircle(Offset(tipX, tipY), 5.5, Paint()..color = scoreColor);
    canvas.drawCircle(
      Offset(tipX, tipY),
      3,
      Paint()..color = Colors.white.withValues(alpha: 0.85),
    );
  }

  @override
  bool shouldRepaint(_ScoreArcPainter old) =>
      old.progress != progress || old.scoreColor != scoreColor;
}
