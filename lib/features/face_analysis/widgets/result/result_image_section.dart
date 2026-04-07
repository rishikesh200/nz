import 'dart:collection';
import 'dart:convert';
import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:http/http.dart' as http;

import 'package:nyufaz/core/config/app_config.dart';
import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/features/face_analysis/config/skin_condition_config.dart';
import 'package:nyufaz/features/face_analysis/models/face_analysis_result.dart';
import 'package:nyufaz/features/face_analysis/widgets/result/severity_bar.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Bounded LRU image-byte cache
// ─────────────────────────────────────────────────────────────────────────────

/// Thread-unsafe but Dart is single-threaded on the UI isolate, so this is safe
/// as long as all access happens on the UI isolate (which it does here).
class _ImageByteCache {
  static const int _maxEntries = 24;

  // LinkedHashMap preserves insertion order → first key = least recently used.
  final LinkedHashMap<String, Uint8List> _map =
      LinkedHashMap<String, Uint8List>();

  bool containsKey(String key) => _map.containsKey(key);

  Uint8List? operator [](String key) {
    if (!_map.containsKey(key)) return null;
    // Promote to most-recently-used by re-inserting at the back.
    final value = _map.remove(key)!;
    _map[key] = value;
    return value;
  }

  void put(String key, Uint8List bytes) {
    if (bytes.isEmpty) return;
    // Remove first so re-insertion moves it to the back (most recently used).
    _map.remove(key);
    if (_map.length >= _maxEntries) {
      _map.remove(_map.keys.first);
    }
    _map[key] = bytes;
  }

  void clear() => _map.clear();
}

// Single shared instance – visible only within this file.
final _imageCache = _ImageByteCache();

// ─────────────────────────────────────────────────────────────────────────────
// Isolate top-level helpers (must be top-level for `compute`)
// ─────────────────────────────────────────────────────────────────────────────

/// Decodes a `data:<mime>;base64,<data>` string off the UI isolate.
/// Returns null on malformed input instead of throwing.
Uint8List? _decodeDataUrlIsolate(String dataUrl) {
  if (!dataUrl.startsWith('data:')) return null;
  final comma = dataUrl.indexOf(',');
  if (comma == -1) return null;
  try {
    return base64Decode(dataUrl.substring(comma + 1));
  } catch (_) {
    return null;
  }
}

/// Decodes a bare base64 string off the UI isolate.
/// Returns null on malformed input.
Uint8List? _decodeBareBase64Isolate(String maybeBase64) {
  try {
    return base64Decode(maybeBase64);
  } catch (_) {
    return null;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Shared async helpers
// ─────────────────────────────────────────────────────────────────────────────

/// Returns true if [url] looks like a raw base64 payload (not an http/data URL).
bool _looksLikeBareBase64(String url) {
  if (url.contains('://') || url.startsWith('/') || url.startsWith('data:')) {
    return false;
  }
  return url.length >= 100;
}

/// Fetch image bytes over HTTP with a 30-second timeout.
/// Returns null on any failure; never throws.
Future<Uint8List?> _fetchImageBytes(String url) async {
  try {
    final response = await http
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 30));
    if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
      return response.bodyBytes;
    }
  } on TimeoutException {
    if (kDebugMode) debugPrint('[ImageLoader] timeout: $url');
  } catch (e) {
    if (kDebugMode) debugPrint('[ImageLoader] fetch error ($url): $e');
  }
  return null;
}

/// Decodes the pixel dimensions of [bytes] without holding a [ui.Image] reference.
Future<Size> _decodeImageSize(Uint8List bytes) {
  final completer = Completer<Size>();
  ui.decodeImageFromList(bytes, (img) {
    try {
      completer.complete(Size(img.width.toDouble(), img.height.toDouble()));
    } catch (e) {
      completer.completeError(e);
    } finally {
      img.dispose();
    }
  });
  return completer.future;
}

/// Resolves an image URL/path/base64 string into raw bytes, using the cache.
/// Runs heavy decoding off the UI isolate via [compute].
/// Returns null when the URL is empty or decoding fails.
Future<Uint8List?> _resolveImageBytes(String url) async {
  if (url.isEmpty) return null;

  // 1. Cache hit (instant, no isolate).
  final cached = _imageCache[url];
  if (cached != null) return cached;

  Uint8List? bytes;

  // 2. Decide strategy based on URL scheme.
  if (url.startsWith('http://') || url.startsWith('https://')) {
    bytes = await _fetchImageBytes(url);
  } else if (url.startsWith('data:')) {
    bytes = await compute(_decodeDataUrlIsolate, url);
  } else if (_looksLikeBareBase64(url)) {
    // Always decode large base64 off the UI thread.
    bytes = await compute(_decodeBareBase64Isolate, url);
  }

  if (bytes != null && bytes.isNotEmpty) {
    _imageCache.put(url, bytes);
  }
  return bytes;
}

// ─────────────────────────────────────────────────────────────────────────────
// ResultImageSection
// ─────────────────────────────────────────────────────────────────────────────

/// Displays the main analysis image with optional segmentation mask overlays,
/// detection bounding-box circles, and a severity bar.
///
/// Design contract:
///  - Fixed [height]; width fills the available space.
///  - [BoxFit.contain] everywhere → full image always visible, never cropped.
///  - When a pipeline concern is selected → show that concern's mask.
///  - Otherwise → show the marked / captured image with detection circles.
///  - Side-view arrows appear when left / right captures are available,
///    unless the selected condition is pipeline-only (front-view only).
class ResultImageSection extends StatefulWidget {
  const ResultImageSection({
    super.key,
    required this.result,
    required this.selectedCondition,
    required this.markedImageUrl,
    required this.imageView,
    required this.onImageViewChanged,
    this.capturedImageUrl,
    this.sideCaptures,
    this.height = 320,
  });

  final FaceAnalysisResult result;
  final String? selectedCondition;
  final String markedImageUrl;
  final String imageView; // 'front' | 'left' | 'right'
  final ValueChanged<String> onImageViewChanged;
  final String? capturedImageUrl;
  final Map<String, String?>? sideCaptures;

  /// Fixed height in logical pixels. Width always fills available space.
  final double height;

  static const List<String> _pipelineConditions = [
    'Hydration',
    'Oxygen',
    'Smoothness',
    'Dullness',
    'Uneven Skintone',
  ];

  // ── Public API ────────────────────────────────────────────────────────────

  /// Warms up the LRU cache with pipeline-mask images in small batches,
  /// yielding between batches so animations / taps stay responsive.
  static Future<void> prewarmPipelineMasksChunked(
    FaceAnalysisResult result, {
    required bool Function() isCancelled,
    int batchSize = 1,
    Duration gap = const Duration(milliseconds: 18),
  }) async {
    final urls = _pipelineMaskUrlsFor(result);
    if (urls.isEmpty) return;

    final effectiveBatchSize = batchSize.clamp(1, 8);
    var processedInBatch = 0;

    for (final url in urls) {
      if (isCancelled()) return;
      if (_imageCache.containsKey(url)) continue;

      try {
        final bytes = await _resolveImageBytes(url);
        if (bytes != null && bytes.isNotEmpty) {
          _imageCache.put(url, bytes);
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[ResultImageSection] chunk prewarm error: $e');
        }
      }

      processedInBatch++;
      if (processedInBatch >= effectiveBatchSize) {
        processedInBatch = 0;
        await Future<void>.delayed(gap > Duration.zero ? gap : Duration.zero);
      } else {
        // Yield at least once per item.
        await Future<void>.delayed(Duration.zero);
      }
    }
  }

  /// Convenience wrapper – prewarms all pipeline masks sequentially.
  static Future<void> prewarmPipelineMasks(FaceAnalysisResult result) async {
    try {
      final urls = _pipelineMaskUrlsFor(result);
      for (final url in urls) {
        if (_imageCache.containsKey(url)) continue;
        try {
          final bytes = await _resolveImageBytes(url);
          if (bytes != null && bytes.isNotEmpty) _imageCache.put(url, bytes);
        } catch (e) {
          if (kDebugMode) {
            debugPrint('[ResultImageSection] prewarm error ($url): $e');
          }
        }
        await Future<void>.delayed(Duration.zero);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ResultImageSection] prewarmPipelineMasks failed: $e');
      }
    }
  }

  /// Releases all decoded image bytes cached in this session.
  static void clearMemoryCache() => _imageCache.clear();

  // ── Private helpers ───────────────────────────────────────────────────────

  static List<String> _pipelineMaskUrlsFor(FaceAnalysisResult result) {
    final skinConditions = result.skinConditions;
    if (skinConditions == null || skinConditions.isEmpty) return const [];

    final base = AppConfig.faceAnalysisBaseUrl.replaceAll(RegExp(r'/$'), '');
    final urls = <String>[];

    for (final name in _pipelineConditions) {
      final key = name.toLowerCase().replaceAll(' ', '_');
      final mask = (skinConditions[key] ?? skinConditions[name])?.maskDataUrl;
      if (mask == null || mask.isEmpty) continue;
      urls.add(_resolveBaseUrl(mask, base));
    }
    return urls;
  }

  String? _getConditionMaskUrl(String conditionName) {
    final key = conditionName.toLowerCase().replaceAll(' ', '_');
    final mask =
        (result.skinConditions?[key] ?? result.skinConditions?[conditionName])
            ?.maskDataUrl;
    if (mask == null || mask.isEmpty) return null;
    final base = AppConfig.faceAnalysisBaseUrl.replaceAll(RegExp(r'/$'), '');
    return _resolveBaseUrl(mask, base);
  }

  /// Prepends [base] to relative paths; leaves http / data URLs untouched.
  static String _resolveBaseUrl(String path, String base) {
    if (path.startsWith('/')) return '$base$path';
    if (!path.startsWith('http') && !path.startsWith('data:')) {
      return '$base/$path';
    }
    return path;
  }

  @override
  State<ResultImageSection> createState() => _ResultImageSectionState();
}

// ─────────────────────────────────────────────────────────────────────────────

class _ResultImageSectionState extends State<ResultImageSection> {
  @override
  Widget build(BuildContext context) {
    final result = widget.result;
    final sideMarked =
        result.sideMarkedImageDataUrls ?? const <String, String>{};
    final sideCaptures = widget.sideCaptures ?? const <String, String?>{};

    final hasLeft =
        (sideCaptures['left']?.isNotEmpty ?? false) ||
        (sideMarked['left']?.isNotEmpty ?? false);
    final hasRight =
        (sideCaptures['right']?.isNotEmpty ?? false) ||
        (sideMarked['right']?.isNotEmpty ?? false);

    final selected = widget.selectedCondition;

    // Pipeline-mask conditions are front-only.
    final sideEnabledForSelection =
        selected == null ||
        !ResultImageSection._pipelineConditions.contains(selected);

    // If a pipeline condition is selected while showing a side view, snap back
    // to front on the next frame (avoid calling callbacks during build).
    if (!sideEnabledForSelection && widget.imageView != 'front') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.onImageViewChanged('front');
      });
    }

    final effectiveView = switch (widget.imageView) {
      'left' => hasLeft ? 'left' : 'front',
      'right' => hasRight ? 'right' : 'front',
      _ => 'front',
    };
    final isFront = effectiveView == 'front';

    String normalizeMarkedUrl(String url) {
      if (url.startsWith('/')) {
        final base = AppConfig.faceAnalysisBaseUrl.replaceAll(
          RegExp(r'/$'),
          '',
        );
        return '$base$url';
      }
      return url;
    }

    final String markedForView = isFront
        ? widget.markedImageUrl
        : (sideMarked[effectiveView]?.isNotEmpty == true
              ? normalizeMarkedUrl(sideMarked[effectiveView]!)
              : widget.markedImageUrl);

    final String? capturedForView = isFront
        ? widget.capturedImageUrl
        : (selected != null ? sideCaptures[effectiveView] : null);

    final List<SkinDetectionItem>? detectionsForView = isFront
        ? (result.frontDetections ?? result.detections)
        : (result.sideDetectionsByKey?[effectiveView] ?? result.detections);

    final showPipelineMask =
        selected != null &&
        result.skinConditions != null &&
        ResultImageSection._pipelineConditions.contains(selected);

    final conditionMaskUrl = showPipelineMask
        ? widget._getConditionMaskUrl(selected)
        : null;

    final bool showSeverityOnImage =
        isFront &&
        selected != null &&
        result.skinConditions != null &&
        ResultImageSection._pipelineConditions.contains(selected);

    final double? severityScore = showSeverityOnImage
        ? (result
                  .skinConditions![selected.toLowerCase().replaceAll(' ', '_')]
                  ?.score ??
              result.skinConditions![selected]?.score)
        : null;

    final String baseKeyUrl = (capturedForView?.isNotEmpty ?? false)
        ? capturedForView!
        : markedForView;

    // Derive a stable key that only changes when the underlying source changes.
    final imageKey = (showPipelineMask && conditionMaskUrl != null)
        ? ValueKey<String>('mask_${conditionMaskUrl.hashCode}_$effectiveView')
        : ValueKey<String>('main_${baseKeyUrl.hashCode}_$effectiveView');

    return SizedBox(
      height: widget.height.h,
      width: double.infinity,
      child: Stack(
        children: [
          // ── Image layer (crossfades on source change) ─────────────────────
          ClipRRect(
            borderRadius: BorderRadius.circular(24.r),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              switchInCurve: Curves.easeInOut,
              switchOutCurve: Curves.easeInOut,
              transitionBuilder: (child, animation) =>
                  FadeTransition(opacity: animation, child: child),
              child: _imageLayer(
                key: imageKey,
                showPipelineMask: showPipelineMask,
                conditionMaskUrl: conditionMaskUrl,
                severityScore: severityScore,
                capturedForView: capturedForView,
                markedForView: markedForView,
                detectionsForView: detectionsForView,
              ),
            ),
          ),

          // ── Left arrow ────────────────────────────────────────────────────
          if (sideEnabledForSelection && (hasLeft || hasRight))
            if ((widget.imageView == 'front' && hasLeft) ||
                widget.imageView == 'right')
              Positioned(
                left: 6.w,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _ArrowButton(
                    icon: Icons.chevron_left,
                    onTap: () => widget.imageView == 'front'
                        ? widget.onImageViewChanged('left')
                        : widget.onImageViewChanged('front'),
                  ),
                ),
              ),

          // ── Right arrow ───────────────────────────────────────────────────
          if (sideEnabledForSelection && (hasLeft || hasRight))
            if ((widget.imageView == 'front' && hasRight) ||
                widget.imageView == 'left')
              Positioned(
                right: 6.w,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _ArrowButton(
                    icon: Icons.chevron_right,
                    onTap: () => widget.imageView == 'front'
                        ? widget.onImageViewChanged('right')
                        : widget.onImageViewChanged('front'),
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _imageLayer({
    required Key key,
    required bool showPipelineMask,
    required String? conditionMaskUrl,
    required double? severityScore,
    required String? capturedForView,
    required String markedForView,
    required List<SkinDetectionItem>? detectionsForView,
  }) {
    if (showPipelineMask &&
        conditionMaskUrl != null &&
        conditionMaskUrl.isNotEmpty) {
      return _ConditionMaskImage(
        key: key,
        imageUrl: conditionMaskUrl,
        selectedCondition: widget.selectedCondition,
        severityScore: severityScore,
      );
    }

    final baseImageUrl = (capturedForView?.isNotEmpty ?? false)
        ? capturedForView!
        : markedForView;

    return _MainResultImage(
      key: key,
      imageUrl: baseImageUrl,
      detections: detectionsForView,
      selectedCondition: widget.selectedCondition,
      severityScore: severityScore,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Small stateless helpers
// ─────────────────────────────────────────────────────────────────────────────

/// Tappable circular arrow button used for left / right view switching.
class _ArrowButton extends StatelessWidget {
  const _ArrowButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.28),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(
            icon,
            color: Colors.white.withValues(alpha: 0.95),
            size: 30,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Geometry helpers
// ─────────────────────────────────────────────────────────────────────────────

Rect _calculateImageRect({
  required Size containerSize,
  required int imageWidth,
  required int imageHeight,
}) {
  final fitted = applyBoxFit(
    BoxFit.contain,
    Size(imageWidth.toDouble(), imageHeight.toDouble()),
    containerSize,
  );
  return Alignment.center.inscribe(
    fitted.destination,
    Offset.zero & containerSize,
  );
}

int? _cacheDimensionForLogicalPx(double logicalPx, double dpr) {
  if (!logicalPx.isFinite || logicalPx <= 0) return null;
  final effectiveDpr = (dpr.isFinite && dpr > 0) ? dpr : 1.0;
  final px = (logicalPx * effectiveDpr).round();
  return px.clamp(64, 4096);
}

({int? cacheWidth, int? cacheHeight}) _cacheSizeForRect(
  BuildContext context,
  Rect rect,
) {
  final dpr = MediaQuery.devicePixelRatioOf(context);
  return (
    cacheWidth: _cacheDimensionForLogicalPx(rect.width, dpr),
    cacheHeight: _cacheDimensionForLogicalPx(rect.height, dpr),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// _MainResultImage – thin router
// ─────────────────────────────────────────────────────────────────────────────

class _MainResultImage extends StatelessWidget {
  const _MainResultImage({
    super.key,
    required this.imageUrl,
    this.detections,
    this.selectedCondition,
    this.severityScore,
  });

  final String imageUrl;
  final List<SkinDetectionItem>? detections;
  final String? selectedCondition;
  final double? severityScore;

  @override
  Widget build(BuildContext context) {
    final sel = selectedCondition;
    final filtered = (detections != null && sel != null && sel.isNotEmpty)
        ? _MarkedImageWithOverlay.filterDetectionsForDisplay(detections!, sel)
        : <SkinDetectionItem>[];

    final hasOverlay = filtered.any(
      (d) => d.bbox != null && d.bbox!.length >= 4,
    );

    if (!hasOverlay) {
      return _SingleUrlImage(
        key: const ValueKey<String>('main_img'),
        dataUrl: imageUrl,
        selectedCondition: selectedCondition,
        severityScore: severityScore,
      );
    }

    return _MarkedImageWithOverlay(
      imageUrl: imageUrl,
      detections: filtered,
      selectedCondition: selectedCondition,
      severityScore: severityScore,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _MarkedImageWithOverlay
// ─────────────────────────────────────────────────────────────────────────────

class _MarkedImageWithOverlay extends StatefulWidget {
  const _MarkedImageWithOverlay({
    required this.imageUrl,
    required this.detections,
    this.selectedCondition,
    this.severityScore,
  });

  final String imageUrl;
  final List<SkinDetectionItem> detections;
  final String? selectedCondition;
  final double? severityScore;

  static List<SkinDetectionItem> filterDetectionsForDisplay(
    List<SkinDetectionItem> detections,
    String? selectedCondition,
  ) {
    if (selectedCondition == null || selectedCondition.isEmpty) return [];
    return detections
        .where(
          (d) =>
              d.className == selectedCondition ||
              getConditionDisplayName(d.className) == selectedCondition,
        )
        .toList();
  }

  @override
  State<_MarkedImageWithOverlay> createState() =>
      _MarkedImageWithOverlayState();
}

class _MarkedImageWithOverlayState extends State<_MarkedImageWithOverlay> {
  // Generation counter – each load gets a unique token; stale completions are
  // silently dropped instead of updating disposed / switched state.
  int _generation = 0;

  Uint8List? _bytes;
  Uint8List? _previousBytes; // keep last good frame to avoid gray flashes
  int? _imageWidth;
  int? _imageHeight;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load(widget.imageUrl);
  }

  @override
  void didUpdateWidget(covariant _MarkedImageWithOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) _load(widget.imageUrl);
  }

  @override
  void dispose() {
    // Invalidate any in-flight load by bumping the generation.
    _generation++;
    super.dispose();
  }

  Future<void> _load(String url) async {
    if (!mounted) return;
    if (url.isEmpty) {
      setState(() {
        _bytes = null;
        _previousBytes = null;
        _imageWidth = _imageHeight = null;
        _loading = false;
      });
      return;
    }

    final gen = ++_generation;

    // Show spinner, but keep previous frame visible via _previousBytes.
    if (mounted) setState(() => _loading = true);

    Uint8List? bytes;
    try {
      bytes = await _resolveImageBytes(url);
    } catch (e) {
      if (kDebugMode) debugPrint('[MarkedImage] load error: $e');
    }

    if (!mounted || _generation != gen) return; // widget gone or URL changed

    if (bytes == null || bytes.isEmpty) {
      setState(() => _loading = false);
      return;
    }

    // Decode dimensions off the UI thread via platform callback; this is
    // inherently synchronous internally but decodeImageFromList posts to
    // the raster isolate, keeping the UI thread free.
    ui.decodeImageFromList(bytes, (img) {
      if (!mounted || _generation != gen) {
        img.dispose();
        return;
      }
      setState(() {
        _previousBytes = _bytes ?? bytes;
        _bytes = bytes;
        _imageWidth = img.width;
        _imageHeight = img.height;
        _loading = false;
      });
      img.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final displayBytes = _bytes ?? _previousBytes;

    if (displayBytes == null || _imageWidth == null || _imageHeight == null) {
      return _ImagePlaceholder(loading: _loading);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final containerSize = Size(constraints.maxWidth, constraints.maxHeight);
        final rect = _calculateImageRect(
          containerSize: containerSize,
          imageWidth: _imageWidth!,
          imageHeight: _imageHeight!,
        );
        final cache = _cacheSizeForRect(context, rect);

        final filtered = _MarkedImageWithOverlay.filterDetectionsForDisplay(
          widget.detections,
          widget.selectedCondition,
        );

        return ClipRRect(
          borderRadius: BorderRadius.circular(24.r),
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              // ── Base image with crossfade between frames ──────────────────
              Positioned.fromRect(
                rect: rect,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24.r),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: Image.memory(
                      displayBytes,
                      key: ValueKey<int>(displayBytes.hashCode),
                      fit: BoxFit.cover,
                      cacheWidth: cache.cacheWidth,
                      cacheHeight: cache.cacheHeight,
                    ),
                  ),
                ),
              ),

              // ── Detection circle overlay ──────────────────────────────────
              Positioned.fill(
                child: CustomPaint(
                  painter: _DetectionOverlayPainter(
                    detections: filtered,
                    selectedCondition: widget.selectedCondition,
                    imageWidth: _imageWidth!,
                    imageHeight: _imageHeight!,
                  ),
                ),
              ),

              // ── White border ──────────────────────────────────────────────
              Positioned.fromRect(
                rect: rect,
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.white, width: 3),
                    borderRadius: BorderRadius.circular(24.r),
                  ),
                ),
              ),

              // ── Severity bar ──────────────────────────────────────────────
              if (widget.selectedCondition != null &&
                  widget.severityScore != null)
                Positioned(
                  left: rect.left,
                  right: containerSize.width - rect.right,
                  bottom: containerSize.height - rect.bottom,
                  child: SeverityBar(
                    conditionName: widget.selectedCondition!,
                    score: widget.severityScore!,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _DetectionOverlayPainter
// ─────────────────────────────────────────────────────────────────────────────

class _DetectionOverlayPainter extends CustomPainter {
  const _DetectionOverlayPainter({
    required this.detections,
    required this.selectedCondition,
    required this.imageWidth,
    required this.imageHeight,
  });

  final List<SkinDetectionItem> detections;
  final String? selectedCondition;
  final int imageWidth;
  final int imageHeight;

  // Noise controls: keep only highest-signal overlays.
  static const int _maxDraw = 10;
  static const double _minConfidence = 0.20;
  static const double _clusterIoUThreshold = 0.75;
  static const Set<String> _eyeConditionsOnePerEye = {
    'Dark circle',
    'Eye Bags',
  };

  static List<SkinDetectionItem> _mergeUnderEyeOnePerEyeIfNeeded(
    List<SkinDetectionItem> input, {
    required String? conditionName,
    required int imageWidth,
  }) {
    if (input.isEmpty || conditionName == null) return input;
    if (!_eyeConditionsOnePerEye.contains(conditionName)) return input;
    if (imageWidth <= 0) return input;

    final midX = imageWidth / 2.0;
    final left = <SkinDetectionItem>[];
    final right = <SkinDetectionItem>[];

    for (final d in input) {
      final bb = d.bbox;
      if (bb == null || bb.length < 4) continue;
      final cx = (bb[0] + bb[2]) / 2.0;
      if (cx < midX) {
        left.add(d);
      } else {
        right.add(d);
      }
    }

    SkinDetectionItem? mergeSide(List<SkinDetectionItem> list) {
      if (list.isEmpty) return null;
      if (list.length == 1) return list[0];

      var minX = double.infinity;
      var minY = double.infinity;
      var maxX = -double.infinity;
      var maxY = -double.infinity;
      var best = list[0];

      for (final d in list) {
        final bb = d.bbox;
        if (bb != null && bb.length >= 4) {
          minX = math.min(minX, bb[0]);
          minY = math.min(minY, bb[1]);
          maxX = math.max(maxX, bb[2]);
          maxY = math.max(maxY, bb[3]);
        }
        if (d.confidence > best.confidence) best = d;
      }

      if (minX == double.infinity) return list[0];
      return SkinDetectionItem(
        classId: best.classId,
        className: best.className,
        confidence: best.confidence,
        score: best.score,
        lowConfidence: best.lowConfidence,
        bbox: <double>[minX, minY, maxX, maxY],
      );
    }

    final out = <SkinDetectionItem>[];
    final mergedLeft = mergeSide(left);
    final mergedRight = mergeSide(right);
    if (mergedLeft != null) out.add(mergedLeft);
    if (mergedRight != null) out.add(mergedRight);
    return out;
  }

  static double _iou(List<double> a, List<double> b) {
    if (a.length < 4 || b.length < 4) return 0.0;
    final ix1 = math.max(a[0], b[0]);
    final iy1 = math.max(a[1], b[1]);
    final ix2 = math.min(a[2], b[2]);
    final iy2 = math.min(a[3], b[3]);
    if (ix2 <= ix1 || iy2 <= iy1) return 0.0;
    final inter = (ix2 - ix1) * (iy2 - iy1);
    final areaA = math.max(1.0, (a[2] - a[0]) * (a[3] - a[1]));
    final areaB = math.max(1.0, (b[2] - b[0]) * (b[3] - b[1]));
    return inter / (areaA + areaB - inter);
  }

  /// Clusters detections that overlap heavily (IoU >= 0.75) so overlapping boxes remain visible.
  /// For each cluster, returns the highest-confidence detection + stacked count.
  static List<({SkinDetectionItem det, int stackedCount})> _clusterDetections(
    List<SkinDetectionItem> input,
  ) {
    final valid =
        input
            .where(
              (d) =>
                  d.confidence >= _minConfidence &&
                  d.bbox != null &&
                  d.bbox!.length >= 4,
            )
            .toList()
          ..sort((a, b) => b.confidence.compareTo(a.confidence));

    final clusters = <List<SkinDetectionItem>>[];
    final used = List.filled(valid.length, false);

    for (var i = 0; i < valid.length; i++) {
      if (used[i]) continue;
      final base = valid[i];
      final cluster = <SkinDetectionItem>[base];
      used[i] = true;
      for (var j = i + 1; j < valid.length; j++) {
        if (used[j]) continue;
        if (_iou(base.bbox!, valid[j].bbox!) >= _clusterIoUThreshold) {
          used[j] = true;
          cluster.add(valid[j]);
        }
      }
      clusters.add(cluster);
    }

    final result = <({SkinDetectionItem det, int stackedCount})>[];
    for (final cluster in clusters) {
      final best = cluster.reduce(
        (a, b) => (b.confidence > a.confidence) ? b : a,
      );
      result.add((det: best, stackedCount: cluster.length));
    }
    result.sort((a, b) => b.det.confidence.compareTo(a.det.confidence));
    if (result.length > _maxDraw) return result.sublist(0, _maxDraw);
    return result;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final FittedSizes fs = applyBoxFit(
      BoxFit.contain,
      Size(imageWidth.toDouble(), imageHeight.toDouble()),
      size,
    );
    final Rect destRect = Alignment.center.inscribe(
      fs.destination,
      Rect.fromLTWH(0, 0, size.width, size.height),
    );
    final double scaleX = destRect.width / imageWidth;
    final double scaleY = destRect.height / imageHeight;
    final double avgScale = (scaleX + scaleY) / 2;

    final merged = _mergeUnderEyeOnePerEyeIfNeeded(
      detections,
      conditionName: selectedCondition,
      imageWidth: imageWidth,
    );
    final clusteredList = _clusterDetections(merged);
    final strokeWidth = math.max(1.0, 2.5 * avgScale);

    for (final item in clusteredList) {
      final d = item.det;
      final bbox = d.bbox!;
      final cx = (bbox[0] + bbox[2]) / 2;
      final cy = (bbox[1] + bbox[3]) / 2;
      final w = bbox[2] - bbox[0];
      final h = bbox[3] - bbox[1];
      final r = (w > h ? w : h) / 2;

      final screenCx = destRect.left + cx * scaleX;
      final screenCy = destRect.top + cy * scaleY;
      final screenW = math.max(1.0, w * scaleX);
      final screenH = math.max(1.0, h * scaleY);
      final screenR = r * avgScale;
      if (screenR <= 0) continue;

      final color = getColorByClassId(d.classId);

      if (d.classId == 3 || d.classId == 15) {
        // Under-eye crescent shape
        _drawUnderEyeShape(
          canvas,
          screenCx,
          screenCy,
          screenR,
          color,
          avgScale,
        );
      } else if (d.classId == 0 || d.classId == 11) {
        // Large area: feathered radial gradient rect
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(screenCx, screenCy),
              width: screenW,
              height: screenH,
            ),
            Radius.circular(math.min(screenW, screenH) * 0.2),
          ),
          Paint()
            ..shader = ui.Gradient.radial(
              Offset(screenCx, screenCy),
              screenR * 1.2,
              [
                color.withValues(alpha: 0.35),
                color.withValues(alpha: 0.18),
                color.withValues(alpha: 0.06),
                color.withValues(alpha: 0.0),
              ],
              const [0.0, 0.45, 0.75, 1.0],
            )
            ..style = PaintingStyle.fill,
        );
      } else {
        // Plain circle
        canvas.drawCircle(
          Offset(screenCx, screenCy),
          screenR,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeWidth,
        );
      }
    }
  }

  static void _drawUnderEyeShape(
    Canvas canvas,
    double cx,
    double cy,
    double r,
    Color color,
    double scale,
  ) {
    const offsetUpRatio = 0.22;
    const curveBulgeRatio = 0.32;
    final adjustedCy = cy - r * offsetUpRatio;
    final bulge = r * curveBulgeRatio;
    final rect = Rect.fromCircle(center: Offset(cx, adjustedCy), radius: r);

    final path = Path()
      ..moveTo(cx + r, adjustedCy)
      ..arcTo(rect, 0, math.pi, false)
      ..quadraticBezierTo(cx, adjustedCy + bulge, cx + r, adjustedCy)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                color.withValues(alpha: 0.65),
                color.withValues(alpha: 0.48),
                color.withValues(alpha: 0.32),
                color.withValues(alpha: 0.20),
                color.withValues(alpha: 0.18),
              ],
              stops: const [0.0, 0.3, 0.55, 0.78, 1.0],
            ).createShader(
              Rect.fromCircle(center: Offset(cx, adjustedCy), radius: r * 1.25),
            )
        ..style = PaintingStyle.fill,
    );

    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, 2.0 * scale)
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _DetectionOverlayPainter old) =>
      imageWidth != old.imageWidth ||
      imageHeight != old.imageHeight ||
      !listEquals(detections, old.detections);
}
// ─────────────────────────────────────────────────────────────────────────────
// _ConditionMaskImage
// ─────────────────────────────────────────────────────────────────────────────

class _ConditionMaskImage extends StatelessWidget {
  const _ConditionMaskImage({
    super.key,
    required this.imageUrl,
    this.selectedCondition,
    this.severityScore,
  });

  final String imageUrl;
  final String? selectedCondition;
  final double? severityScore;

  @override
  Widget build(BuildContext context) {
    return _SingleUrlImage(
      // Stable key per URL so state is reused while the same mask is shown.
      key: ValueKey<int>(imageUrl.hashCode),
      dataUrl: imageUrl,
      selectedCondition: selectedCondition,
      severityScore: severityScore,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SingleUrlImage
// ─────────────────────────────────────────────────────────────────────────────

class _SingleUrlImage extends StatefulWidget {
  const _SingleUrlImage({
    super.key,
    required this.dataUrl,
    this.selectedCondition,
    this.severityScore,
  });

  final String dataUrl;
  final String? selectedCondition;
  final double? severityScore;

  @override
  State<_SingleUrlImage> createState() => _SingleUrlImageState();
}

class _SingleUrlImageState extends State<_SingleUrlImage> {
  // Generation token – prevents stale completions from updating state.
  int _generation = 0;

  String? _loadingUrl;
  Uint8List? _imageBytes;
  Uint8List? _previousImageBytes; // holds last frame to avoid gray flash

  // Cached decoded-size future; invalidated when byte content changes.
  Future<Size>? _sizeFuture;
  int? _sizeFutureBytesHash;

  @override
  void initState() {
    super.initState();
    _load(widget.dataUrl);
  }

  @override
  void didUpdateWidget(covariant _SingleUrlImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dataUrl != widget.dataUrl) _load(widget.dataUrl);
  }

  @override
  void dispose() {
    _generation++; // invalidate any in-flight load
    super.dispose();
  }

  Future<void> _load(String url) async {
    if (!mounted) return;

    if (url.isEmpty) {
      setState(() {
        _loadingUrl = null;
        _imageBytes = null;
        _previousImageBytes = null;
      });
      return;
    }

    // Already loading this URL.
    if (url == _loadingUrl) return;

    // ── Cache hit – synchronous path ────────────────────────────────────
    final cached = _imageCache[url];
    if (cached != null) {
      setState(() {
        _loadingUrl = null;
        _previousImageBytes = _imageBytes ?? cached;
        _imageBytes = cached;
      });
      return;
    }

    // ── Cache miss – async path ──────────────────────────────────────────
    // Mark loading without blanking the current image (keeps old frame).
    final gen = ++_generation;
    _loadingUrl = url;
    // Do NOT null out _imageBytes here – old frame stays visible.

    Uint8List? bytes;
    try {
      bytes = await _resolveImageBytes(url);
    } catch (e) {
      if (kDebugMode) debugPrint('[SingleUrlImage] load error: $e');
    }

    if (!mounted || _generation != gen) return; // stale or disposed

    setState(() {
      _loadingUrl = null;
      if (bytes != null && bytes.isNotEmpty) {
        _previousImageBytes = _imageBytes ?? bytes;
        _imageBytes = bytes;
      }
      // On failure, keep showing the previous frame if one exists.
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.dataUrl.isEmpty) return _ImagePlaceholder.error();

    final displayBytes = _imageBytes ?? _previousImageBytes;

    if (displayBytes == null || displayBytes.isEmpty) {
      return _ImagePlaceholder(loading: _loadingUrl != null);
    }

    // Reuse the same Future as long as the byte content hasn't changed.
    final bytesHash = displayBytes.hashCode;
    if (_sizeFutureBytesHash != bytesHash) {
      _sizeFutureBytesHash = bytesHash;
      _sizeFuture = _decodeImageSize(displayBytes);
    }

    return FutureBuilder<Size>(
      future: _sizeFuture,
      builder: (context, snapshot) {
        if (!snapshot.hasData) return _ImagePlaceholder(loading: true);

        final imgSize = snapshot.data!;

        return LayoutBuilder(
          builder: (context, constraints) {
            final containerSize = Size(
              constraints.maxWidth,
              constraints.maxHeight,
            );
            final rect = _calculateImageRect(
              containerSize: containerSize,
              imageWidth: imgSize.width.round(),
              imageHeight: imgSize.height.round(),
            );
            final cache = _cacheSizeForRect(context, rect);

            return ClipRRect(
              borderRadius: BorderRadius.circular(24.r),
              child: Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  // ── Image with crossfade between frames ────────────────
                  Positioned.fromRect(
                    rect: rect,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24.r),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        child: Image.memory(
                          displayBytes,
                          key: ValueKey<int>(displayBytes.hashCode),
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          cacheWidth: cache.cacheWidth,
                          cacheHeight: cache.cacheHeight,
                        ),
                      ),
                    ),
                  ),

                  // ── White border ───────────────────────────────────────
                  Positioned.fromRect(
                    rect: rect,
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.white, width: 3),
                        borderRadius: BorderRadius.circular(24.r),
                      ),
                    ),
                  ),

                  // ── Severity bar ───────────────────────────────────────
                  if (widget.selectedCondition != null &&
                      widget.severityScore != null)
                    Positioned(
                      left: rect.left + 12,
                      right: containerSize.width - rect.right + 12,
                      bottom: containerSize.height - rect.bottom + 12,
                      child: SeverityBar(
                        conditionName: widget.selectedCondition!,
                        score: widget.severityScore!,
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Shared placeholder widget
// ─────────────────────────────────────────────────────────────────────────────

class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder({this.loading = false});

  const _ImagePlaceholder.error() : loading = false;

  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.black12,
        borderRadius: BorderRadius.circular(16.r),
      ),
      child: Center(
        child: loading
            ? const SizedBox(
                width: 32,
                height: 32,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(
                Icons.image_not_supported_outlined,
                size: 48.sp,
                color: AppColors.textPrimary.withValues(alpha: 0.4),
              ),
      ),
    );
  }
}
