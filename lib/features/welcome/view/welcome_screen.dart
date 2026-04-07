import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nyufaz/core/widgets/common/app_page_scaffold.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/features/face_analysis/widgets/animated_start_button.dart';
import 'package:nyufaz/core/layout/app_layout.dart';
import 'package:nyufaz/features/face_analysis/services/skin_analysis_session_flow.dart';
import 'package:nyufaz/features/cart/providers/cart_provider.dart';
import 'package:nyufaz/features/session_app_data/models/session_app_data_models.dart';
import 'package:nyufaz/features/session_app_data/models/page_setup_page_background.dart';
import 'package:nyufaz/features/session_app_data/providers/session_app_data_providers.dart';

final _welcomeStartInProgressProvider = StateProvider<bool>((ref) => false);

/// Welcome screen (onboarding) — skin health CTA, then → Before We Begin.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  String _toPlainText(String input) {
    var s = input;
    if (s.trim().isEmpty) return '';

    // Common HTML to plain-text conversions (keep it lightweight; no WebView).
    s = s.replaceAll(RegExp(r'<\s*br\s*/?\s*>', caseSensitive: false), '\n');
    s = s.replaceAll(RegExp(r'</\s*p\s*>', caseSensitive: false), '\n');
    s = s.replaceAll(RegExp(r'<\s*/?\s*div\s*>', caseSensitive: false), '\n');

    // Remove all remaining tags.
    s = s.replaceAll(
      RegExp(r'<[^>]*>', caseSensitive: false, dotAll: true),
      '',
    );

    // Decode a few common entities.
    s = s
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'");

    // Normalize whitespace.
    s = s.replaceAll(RegExp(r'[ \t\r\f\v]+'), ' ');
    s = s.replaceAll(RegExp(r'\n[ \t]+'), '\n');
    s = s.replaceAll(RegExp(r'\n{3,}'), '\n\n');
    return s.trim();
  }

  String _decodeHtmlEntities(String input) {
    return input
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&#x27;', "'");
  }

  List<_RichTextBlock> _parseDescriptionBlocks(String html) {
    final raw = html.trim();
    if (raw.isEmpty) return const <_RichTextBlock>[];

    final out = <_RichTextBlock>[];
    final tagRegex = RegExp(
      r'<\s*(h1|h2|p)[^>]*>(.*?)<\s*/\s*\1\s*>',
      caseSensitive: false,
      dotAll: true,
    );

    for (final m in tagRegex.allMatches(raw)) {
      final tag = (m.group(1) ?? '').toLowerCase();
      final inner = m.group(2) ?? '';
      final text = _toPlainText(_decodeHtmlEntities(inner));
      if (text.isEmpty) continue;
      out.add(_RichTextBlock(tag: tag, text: text));
    }

    // Fallback if backend returns plain text or unexpected tags only.
    if (out.isEmpty) {
      final text = _toPlainText(_decodeHtmlEntities(raw));
      if (text.isNotEmpty) {
        out.add(_RichTextBlock(tag: 'p', text: text));
      }
    }
    return out;
  }

  Widget _buildRichDescription(
    BuildContext context,
    List<_RichTextBlock> blocks,
  ) {
    if (blocks.isEmpty) return const SizedBox.shrink();
    return Column(
      children: blocks.map((b) {
        final style = switch (b.tag) {
          'h1' => Theme.of(context).textTheme.headlineMedium?.copyWith(
            color: AppColors.primary,
            fontWeight: FontWeight.w800,
            height: 1.18,
          ),
          'h2' => Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: AppColors.primary,
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
          _ => Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: AppColors.textPrimary.withValues(alpha: 0.95),
            height: 1.5,
            fontWeight: FontWeight.w500,
          ),
        };

        final gap = switch (b.tag) {
          'h1' => 8.0.h,
          'h2' => 12.0.h,
          _ => 0.0,
        };

        return Padding(
          padding: EdgeInsets.only(bottom: gap),
          child: Text(b.text, style: style, textAlign: TextAlign.center),
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final landingAsync = ref.watch(landingPageProvider);
    final pageSetup = ref.watch(pageSetupProvider).valueOrNull;
    final ringColors = PageSetupPageBackground.resolvedBackgroundColors(
      pageSetup?.externalFields ?? const {},
    );

    final landing = landingAsync.valueOrNull;
    final ctaLabel =
        landing?.effectiveCtaLabel ?? SessionLandingPage.defaultCtaLabel;

    final orbPrimary = landing == null
        ? null
        : PageSetupPageBackground.parseCssColor(
            landing.ctaPrimaryColor.trim().isEmpty
                ? null
                : landing.ctaPrimaryColor,
          );
    final orbSecondary = landing == null
        ? null
        : PageSetupPageBackground.parseCssColor(
            landing.ctaSecondaryColor.trim().isEmpty
                ? null
                : landing.ctaSecondaryColor,
          );
    final labelColor = landing == null
        ? null
        : PageSetupPageBackground.parseCssColor(
            landing.ctaTextColor.trim().isEmpty ? null : landing.ctaTextColor,
          );
    final orbGradient = landing?.orbUsesGradient ?? false;

    final headline = 'Discover Your Skin Health in 30 Seconds';
    final description = _toPlainText(landing?.description ?? '');
    final richDescriptionBlocks = _parseDescriptionBlocks(
      landing?.description ?? '',
    );
    final ctaPosition = landing?.ctaPosition.trim() ?? '';
    final thumbnailUrl = landing?.thumbnailUrl.trim() ?? '';

    return AppPageScaffold(
      scrollable: false,
      child: SizedBox.expand(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: AppLayout.contentMaxWidth(context),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 18.h),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (richDescriptionBlocks.isNotEmpty) ...[
                      _buildRichDescription(context, richDescriptionBlocks),
                    ] else ...[
                      Text(
                        headline,
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.bold,
                            ),
                        textAlign: TextAlign.center,
                      ),
                      if (description.isNotEmpty) ...[
                        SizedBox(height: 12.h),
                        Text(
                          description,
                          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: AppColors.textSecondary.withValues(alpha: 0.9),
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 6,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                    SizedBox(height: 35.h),
                    Center(
                      child: thumbnailUrl.isNotEmpty
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(16.r),
                              child: Image.network(
                                thumbnailUrl,
                                width: 420.w,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) =>
                                    Image(
                                      image: const AssetImage(
                                        'assets/images/startscreen_ani.png',
                                      ),
                                      width: 420.w,
                                      fit: BoxFit.cover,
                                    ),
                              ),
                            )
                          : Image(
                              image: const AssetImage(
                                'assets/images/startscreen_ani.png',
                              ),
                              width: 420.w,
                              fit: BoxFit.cover,
                            ),
                    ),
                    SizedBox(height: 40.h),
                    // Testing: AnimatedStartButton instead of AppGradientButton
                    if (ctaPosition == 'top') ...[
                      AnimatedStartButton(
                        key: const ValueKey('welcomeAnimatedStartButton'),
                        label: ctaLabel,
                        ringPrimary: ringColors.primary,
                        ringSecondary: ringColors.secondary,
                        ctaOrbPrimary: orbPrimary,
                        ctaOrbSecondary: orbSecondary,
                        ctaOrbGradient: orbGradient,
                        ctaLabelColor: labelColor,
                        onPressed: () {
                          unawaited(_handleStart(context, ref));
                        },
                        size: 300,
                      ),
                      SizedBox(height: 18.h),
                    ],
                    if (ctaPosition != 'top')
                      AnimatedStartButton(
                        key: const ValueKey('welcomeAnimatedStartButton'),
                        label: ctaLabel,
                        ringPrimary: ringColors.primary,
                        ringSecondary: ringColors.secondary,
                        ctaOrbPrimary: orbPrimary,
                        ctaOrbSecondary: orbSecondary,
                        ctaOrbGradient: orbGradient,
                        ctaLabelColor: labelColor,
                        onPressed: () {
                          unawaited(_handleStart(context, ref));
                        },
                        size: 300,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleStart(BuildContext context, WidgetRef ref) async {
    final inProgress = ref.read(_welcomeStartInProgressProvider);
    if (inProgress) return;
    ref.read(_welcomeStartInProgressProvider.notifier).state = true;
    // Clear prior customer data immediately.
    clearSalonCustomerSession(ref);
    // Start every new journey with an empty cart (avoid cross-session leakage).
    ref.read(cartViewModelProvider).clearCart();
    // Fire app-data/session warmups in background; never block navigation UI.
    ref.read(sessionAppDataWarmupProvider);
    unawaited(
      ensurePersistedSkinAnalysisSession(ref).catchError((_) {
        // Best-effort warmup only; flow can recover later when needed.
        return '';
      }),
    );

    try {
      if (!context.mounted) return;
      final router = GoRouter.of(context);
      router.push('/before-scan');
    } finally {
      ref.read(_welcomeStartInProgressProvider.notifier).state = false;
    }
  }
}

class _RichTextBlock {
  const _RichTextBlock({required this.tag, required this.text});
  final String tag;
  final String text;
}
//     return Scaffold(
//       body: ConicHalfBackground(
//         child: SafeArea(
//           child: Padding(
//             padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 50.h),
//             child: Column(
//               mainAxisAlignment: MainAxisAlignment.start,
//               children: [
//                 SizedBox(height: 64.h),
//                 const _LogoSection(),
//                 SizedBox(height: 100.h),
//                 Text(
//                   'Discover Your Skin Health in 30 Seconds',
//                   style: Theme.of(context).textTheme.labelLarge?.copyWith(
//                     color: AppColors.surface,
//                     fontWeight: FontWeight.bold,
//                   ),
//                   textAlign: TextAlign.center,
//                 ),
//                 SizedBox(height: 35.h),
//                 Center(child: const CenterImage()),
//                 SizedBox(height: 30.h),
//                 Padding(
//                   padding: EdgeInsets.symmetric(horizontal: 2.w),
//                   child: AppGradientButton(
//                     label: 'Start Your Analysis',
//                     onPressed: () {
//                       final router = GoRouter.of(context);
//                       router.push('/stylist-login');
//                     },
//                     iconPath: 'assets/images/start_scanner_icon.png',
//                     minHeight: 56,
//                     widthMode: AppGradientButtonWidth.fit,
//                   ),
//                 ),
//                 const Spacer(),
//                 const _Footer(),
//               ],
//             ),
//           ),
//         ),
//       ),
//     );
//   }
// }

// class _LogoSection extends StatelessWidget {
//   const _LogoSection();

//   @override
//   Widget build(BuildContext context) {
//     return Image.asset(
//       'assets/images/logo.png',
//       height: 100.h,
//       fit: BoxFit.contain,
//       errorBuilder: (context, error, stackTrace) => Icon(
//         Icons.image_not_supported,
//         size: 48.sp,
//         color: AppColors.surface,
//       ),
//     );
//   }
// }

// class _Footer extends StatelessWidget {
//   const _Footer();

//   @override
//   Widget build(BuildContext context) {
//     return Row(
//       mainAxisAlignment: MainAxisAlignment.center,
//       mainAxisSize: MainAxisSize.min,
//       children: [
//         Text(
//           'Powered by ',
//           style: Theme.of(context).textTheme.bodyMedium?.copyWith(
//             color: Colors.black,
//             fontSize: 14.sp,
//           ),
//         ),
//         ShaderMask(
//           blendMode: BlendMode.srcIn,
//           shaderCallback: (bounds) => AppGradients.logo.createShader(bounds),
//           child: Text(
//             'NYUFAZ',
//             style: Theme.of(context).textTheme.titleMedium?.copyWith(
//               fontWeight: FontWeight.bold,
//               color: Colors.white,
//               fontSize: 18.sp,
//             ),
//           ),
//         ),
//       ],
//     );
//   }
// }
