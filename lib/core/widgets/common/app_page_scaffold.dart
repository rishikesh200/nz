import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:nyufaz/core/widgets/common/app_footer.dart';
import 'package:nyufaz/core/widgets/common/app_header.dart';
import 'package:nyufaz/core/widgets/common/conic_half_background.dart';
import 'package:nyufaz/features/session_app_data/providers/session_app_data_providers.dart';

/// Page layout: background + [AppHeader] + [child] + [AppFooter]. Use on every page.
///
/// Example:
/// ```dart
/// AppPageScaffold(child: YourContent())
/// ```
// class AppPageScaffold extends StatelessWidget {
//   const AppPageScaffold({
//     super.key,
//     required this.child,
//     this.showBackButton = true,
//     this.expandedHeight,
//   });

//   /// Page body. Wrapped in [SliverToBoxAdapter] inside the scaffold.
//   final Widget child;
//   final bool showBackButton;
//   final double? expandedHeight;

//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       body: Stack(
//         fit: StackFit.expand,
//         children: [
//           const ConicHalfBackground(),
//           SafeArea(
//             top: false,
//             child: CustomScrollView(
//               slivers: [
//                 SliverAppBar(
//                   expandedHeight: expandedHeight ?? 250.h,
//                   pinned: false,
//                   stretch: true,
//                   backgroundColor: Colors.transparent,
//                   elevation: 0,
//                   scrolledUnderElevation: 0,
//                   leadingWidth: 80.w,
//                   leading: showBackButton && Navigator.of(context).canPop()
//                       ? Transform.translate(
//                           offset: Offset(26.w, 12.h),
//                           child: IconButton(
//                             icon: Image.asset(
//                               'assets/images/appbar_leading.png',
//                               width: 42.w,
//                               height: 42.h,
//                               fit: BoxFit.contain,
//                               errorBuilder: (_, __, ___) => Icon(
//                                 Icons.arrow_back,
//                                 size: 24.sp,
//                                 color: Colors.white,
//                               ),
//                             ),
//                             onPressed: () => Navigator.of(context).pop(),
//                           ),
//                         )
//                       : null,
//                   flexibleSpace: FlexibleSpaceBar(
//                     background: AppHeader(showBackButton: showBackButton),
//                     stretchModes: const [
//                       StretchMode.zoomBackground,
//                       StretchMode.blurBackground,
//                     ],
//                   ),
//                 ),
//                 SliverToBoxAdapter(child: child),
//                 // Footer at bottom of body; when content is short, spacer pushes it to viewport bottom
//                 SliverFillRemaining(
//                   hasScrollBody: false,
//                   child: Column(
//                     mainAxisAlignment: MainAxisAlignment.end,
//                     children: [
//                       const Spacer(),
//                       Padding(
//                         padding: EdgeInsets.only(bottom: 16.h),
//                         child: const Center(child: AppFooter()),
//                       ),
//                     ],
//                   ),
//                 ),
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }
class AppPageScaffold extends ConsumerWidget {
  const AppPageScaffold({
    super.key,
    this.child,
    this.slivers,
    this.showBackButton = true,
    this.showHeader = true,
    this.expandedHeight,
    this.scrollable = true,
  }) : assert(
         child != null || slivers != null || !scrollable,
         'Provide child or slivers',
       );

  /// Box-widget content. The scaffold wraps it in a SliverToBoxAdapter.
  final Widget? child;

  /// Sliver widgets inserted directly into the CustomScrollView.
  /// Use this instead of [child] when you need SliverGrid for virtualization.
  final List<Widget>? slivers;

  final bool showBackButton;
  final bool showHeader;
  final double? expandedHeight;
  final bool scrollable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conicSweep = ref.watch(pageSetupConicSweepProvider);
    final path = _safeCurrentPath(context);
    // Show back everywhere except the base Welcome screen.
    final showBack = showBackButton && path != '/';

    return PopScope(
      // If we show a back button, we own the back behavior to keep it stable.
      canPop: !showBack,
      onPopInvoked: (didPop) {
        if (didPop) return;
        if (!showBack) return;
        // Defer navigation so we don't run pop during unmount/build (avoids crash in finalizeTree).
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          _handleBack(context);
        });
      },
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: ConicHalfBackground(sweep: conicSweep),
            ),
            SafeArea(
              top: false,
              child: scrollable
                  ? _buildScrollable(context, showBack: showBack)
                  : _buildNonScrollable(context, showBack: showBack),
            ),
          ],
        ),
      ),
    );
  }

  String _safeCurrentPath(BuildContext context) {
    try {
      return GoRouterState.of(context).uri.path;
    } catch (_) {
      // In some contexts (overlays / nested navigators), GoRouterState isn't available.
      try {
        return GoRouter.of(context).routeInformationProvider.value.uri.path;
      } catch (_) {
        return '';
      }
    }
  }

  void _handleBack(BuildContext context) {
    final router = GoRouter.of(context);
    final path = _safeCurrentPath(context);

    if (router.canPop()) {
      try {
        router.pop();
      } catch (_) {
        try {
          context.pop();
        } catch (_) {}
      }
      return;
    }

    // Safe route-aware fallbacks when there is no history stack.
    final fallbackPath = switch (path) {
      '/cart' => '/products',
      '/appointment' => '/treatments',
      '/products' => '/summary',
      '/treatments' => '/summary',
      '/summary' => '/skin-goals',
      '/skin-goals' => '/face-analysis-result',
      '/face-analysis-result' => '/before-scan',
      _ => '/',
    };
    try {
      context.go(fallbackPath);
    } catch (_) {
      // Last resort: try Navigator pop if present.
      try {
        Navigator.of(context).maybePop();
      } catch (_) {}
    }
  }

  Widget _buildBackButton(BuildContext context) {
    return Transform.translate(
      offset: Offset(26.w, 12.h),
      child: IconButton(
        icon: Image.asset(
          'assets/images/appbar_leading.png',
          width: 42.w,
          height: 42.h,
          fit: BoxFit.contain,
          cacheWidth: 42,
          cacheHeight: 42,
          errorBuilder: (_, __, ___) =>
              Icon(Icons.arrow_back, size: 24.sp, color: Colors.white),
        ),
        onPressed: () => _handleBack(context),
        tooltip: 'Back',
      ),
    );
  }

  /// Single source of truth: header stack (logo, chip, optional back, menu).
  /// For scrollable: set includeBack false and use SliverAppBar.leading for back to avoid duplicate.
  List<Widget> _buildHeaderOverlays(
    BuildContext context, {
    required bool showBack,
    bool includeBack = true,
  }) {
    return [
      if (showHeader) AppHeader(showBackButton: showBackButton),
      if (includeBack && showBack)
        SafeArea(
          child: Align(
            alignment: Alignment.centerLeft,
            child: _buildBackButton(context),
          ),
        ),
    ];
  }

  Widget _buildScrollable(BuildContext context, {required bool showBack}) {
    return CustomScrollView(
      slivers: [
        _buildAppBar(context, showBack: showBack),

        if (slivers != null)
          ...slivers!
        else
          SliverToBoxAdapter(child: child ?? const SizedBox.shrink()),

        SliverFillRemaining(
          hasScrollBody: false,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              const Spacer(),
              Padding(
                padding: EdgeInsets.only(bottom: 16.h),
                child: const Center(child: AppFooter()),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNonScrollable(BuildContext context, {required bool showBack}) {
    return Column(
      children: [
        SizedBox(
          height: expandedHeight ?? 185.h,
          child: Stack(
            fit: StackFit.expand,
            children: _buildHeaderOverlays(context, showBack: showBack),
          ),
        ),
        Expanded(child: child ?? const SizedBox.shrink()),
        Padding(
          padding: EdgeInsets.only(bottom: 16.h),
          child: const AppFooter(),
        ),
      ],
    );
  }

  SliverAppBar _buildAppBar(BuildContext context, {required bool showBack}) {
    return SliverAppBar(
      expandedHeight: expandedHeight ?? 185.h,
      pinned: false,
      stretch: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false, // ← suppress default leading slot
      actions: const [SizedBox.shrink()],
      // ↓ Remove `leading:` entirely — back button now lives in flexibleSpace
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          fit: StackFit.expand,
          children: _buildHeaderOverlays(
            context,
            showBack: showBack,
            includeBack: true, // ← was false; now back button is here
          ),
        ),
      ),
    );
  }
}
