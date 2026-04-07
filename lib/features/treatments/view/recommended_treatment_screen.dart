import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import 'package:nyufaz/core/config/app_config.dart';
import 'package:nyufaz/core/layout/app_layout.dart';
import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/core/theme/app_gradients.dart';
import 'package:nyufaz/core/widgets/common/app_gradient_button.dart';
import 'package:nyufaz/core/widgets/common/app_page_scaffold.dart';
import 'package:nyufaz/core/widgets/common/glass_surface.dart';
import 'package:nyufaz/core/providers/session_provider.dart';
import 'package:nyufaz/features/session_app_data/providers/session_app_data_providers.dart';
import 'package:nyufaz/features/appointment/providers/saloon_booking_api_provider.dart';
import 'package:nyufaz/features/cart/providers/cart_provider.dart';
import 'package:nyufaz/features/face_analysis/providers/face_analysis_provider.dart';
import 'package:nyufaz/features/treatments/models/treatment_model.dart';
import 'package:nyufaz/features/treatments/view_models/recommended_treatment_view_model.dart';
import 'package:skeletonizer/skeletonizer.dart';

void _showMoreSheet(
  BuildContext context, {
  required String title,
  required List<String> items,
}) {
  if (items.isEmpty) return;
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) {
      return SafeArea(
        child: Padding(
          padding: EdgeInsets.only(left: 16.r, right: 16.r, bottom: 16.r),
          child: GlassSection(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 4.r, vertical: 2.r),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: 12.r),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * 0.6,
                    ),
                    child: SingleChildScrollView(
                      child: Wrap(
                        spacing: 8.r,
                        runSpacing: 8.r,
                        children: items
                            .map((t) => GlassTagChip(label: t))
                            .toList(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

List<Widget> _limitedTagChips(
  BuildContext context, {
  required String title,
  required List<String> items,
  int maxVisible = 2,
}) {
  final visible = items.take(maxVisible).toList();
  final remaining = items.length - visible.length;

  final chips = <Widget>[...visible.map((t) => GlassTagChip(label: t))];

  if (remaining > 0) {
    chips.add(
      GestureDetector(
        onTap: () => _showMoreSheet(context, title: title, items: items),
        child: GlassTagChip(label: '+$remaining more'),
      ),
    );
  }

  return chips;
}

/// AI Recommended Treatment — Packages (first), then Treatments; shared global cart.
class RecommendedTreatmentScreen extends ConsumerStatefulWidget {
  const RecommendedTreatmentScreen({super.key});

  @override
  ConsumerState<RecommendedTreatmentScreen> createState() =>
      _RecommendedTreatmentScreenState();
}

class _RecommendedTreatmentScreenState
    extends ConsumerState<RecommendedTreatmentScreen> {
  final RecommendedTreatmentViewModel _vm =
      RecommendedTreatmentViewModel.instance;
  bool _loadingTreatments = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _loadTreatmentsFromApi(),
    );
  }

  Future<void> _loadTreatmentsFromApi() async {
    if (_loadingTreatments) return;
    setState(() => _loadingTreatments = true);
    final client = ref.read(faceAnalysisApiClientProvider);
    final session = ref.read(sessionProvider);
    final faceResult = ref.read(faceAnalysisResultProvider);
    final sid = (faceResult?.sessionId ?? session.skinAnalysisSessionId).trim();
    final token = session.appSessionToken.trim();
    if (sid.isEmpty) {
      if (mounted) setState(() => _loadingTreatments = false);
      return;
    }

    final config = token.isEmpty
        ? null
        : await ref.read(suggestProductConfigProvider.future).catchError((_) => null);
    if (config != null && !config.treatmentRecommendationsEnabled) {
      _vm.setTreatments([]);
      if (mounted) setState(() => _loadingTreatments = false);
      return;
    }

    final organizationId = config?.organizationId;
    final limit = config?.effectiveTreatmentSuggestLimit() ?? 8;

    final stored = await client.fetchStoredTreatments(
      sessionId: sid,
      appSessionToken: token.isEmpty ? null : token,
      organizationId: organizationId,
    );
    if (stored != null && !stored.isEmpty) {
      _vm.setTreatments(stored.treatments.take(limit).toList());
      if (mounted) setState(() => _loadingTreatments = false);
      return;
    }
    final score = faceResult?.skinScore;
    if (score != null) {
      final condScores = score.skinLabelScores ?? const <String, double>{};
      final detections = (faceResult?.detections ?? const [])
          .map((d) => d.className)
          .where((e) => e.isNotEmpty)
          .toSet()
          .toList();
      final rec = await client.recommendTreatments(
        sessionId: sid,
        conditionScores: condScores,
        detectedConditions: detections,
        skinGoals: session.skinGoals,
        appSessionToken: token.isEmpty ? null : token,
        treatmentSuggestLimit: limit,
        organizationId: organizationId,
      );
      if (rec != null) {
        _vm.setTreatments(rec.treatments.take(limit).toList());
      }
    }
    if (mounted) setState(() => _loadingTreatments = false);
  }

  Future<void> _syncTreatmentCartToBackend() async {
    final session = ref.read(sessionProvider);
    final sessionId = session.skinAnalysisSessionId.trim();
    if (sessionId.isEmpty) return;
    final cart = ref.read(cartViewModelProvider);
    final payload = <TreatmentModel, int>{
      for (final item in cart.treatmentItems) item.treatment: item.quantity,
    };
    try {
      await ref
          .read(saloonBookingApiClientProvider)
          .saveCartTreatments(
            sessionId: sessionId,
            appSessionToken: session.appSessionToken,
            treatments: payload,
          );
    } catch (_) {
      // Best-effort parity with React: UI remains responsive even if save fails.
    }
  }

  @override
  Widget build(BuildContext context) {
    final appToken = ref.watch(
      sessionProvider.select((s) => s.appSessionToken.trim()),
    );
    final suggestCfg = ref.watch(suggestProductConfigProvider).valueOrNull;
    if (appToken.isNotEmpty &&
        suggestCfg != null &&
        !suggestCfg.treatmentRecommendationsEnabled) {
      final pagePadding = AppLayout.pagePadding(context);
      return AppPageScaffold(
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: pagePadding,
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: AppLayout.contentMaxWidth(context),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Treatment recommendations are not enabled for this session.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                              color: AppColors.textPrimary,
                            ),
                      ),
                      SizedBox(height: 24.h),
                      AppGradientButton(
                        label: 'Back',
                        onPressed: () => context.pop(),
                        minHeight: 44,
                        borderRadius: 8,
                        padding: EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    final cartCount = ref.watch(
      cartViewModelProvider.select((c) => c.itemCount),
    );
    final treatmentCount = ref.watch(
      cartViewModelProvider.select(
        (c) => c.treatmentItems.fold<int>(0, (s, e) => s + e.quantity),
      ),
    );

    // Replicate Center + ConstrainedBox centering for all slivers.
    final screenWidth = MediaQuery.sizeOf(context).width;
    final pagePadding = AppLayout.pagePadding(context);
    final hPadding = math.max(
      pagePadding.left,
      (screenWidth - AppLayout.contentMaxWidth(context)) / 2,
    );

    return AppPageScaffold(
      slivers: [
        // ── Header (everything above the treatments grid) ─────────────────
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              hPadding,
              pagePadding.top,
              hPadding,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'AI Recommended Treatment',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 26.h),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'We Found Best ${_vm.totalResultsCount} Results',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                    AppGradientButton(
                      label: 'Cart ${cartCount > 0 ? '$cartCount+' : '0'}',
                      onPressed: () => context.push('/cart'),
                      minHeight: 40,
                      widthMode: AppGradientButtonWidth.fit,
                      padding: EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 8,
                      ),
                      borderRadius: 8,
                      fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
                    ),
                  ],
                ),
                SizedBox(height: 20.h),
                if (_loadingTreatments)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12.0),
                    child: Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
                Text(
                  'Treatments',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: 4.h),
              ],
            ),
          ),
        ),

        // ── Treatments virtualized grid ───────────────────────────────────
        if (_loadingTreatments)
          _TreatmentsSkeletonSliverSection(hPadding: hPadding)
        else if (_vm.treatments.isEmpty && !_loadingTreatments)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: hPadding),
              child: GlassSection(
                child: Text(
                  'No treatment recommendations available for this session.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyLarge?.copyWith(color: AppColors.textPrimary),
                ),
              ),
            ),
          )
        else
          _TreatmentsSliverSection(
            vm: _vm,
            hPadding: hPadding,
            onCartChanged: _syncTreatmentCartToBackend,
          ),

        // ── Footer ───────────────────────────────────────────────────────
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              hPadding,
              0,
              hPadding,
              pagePadding.bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: 80.h),
                Align(
                  alignment: Alignment.centerRight,
                  child: AppGradientButton(
                    label:
                        'Proceed to Checkout ( ${treatmentCount > 0 ? '$treatmentCount' : '0'} )',
                    onPressed: treatmentCount > 0
                        ? () => context.push('/cart')
                        : null,
                    minHeight: 40,
                    widthMode: AppGradientButtonWidth.fit,
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    borderRadius: 8,
                    fontSize: Theme.of(context).textTheme.labelLarge?.fontSize,
                  ),
                ),
                SizedBox(height: 12.h),
                Align(
                  alignment: Alignment.centerLeft,
                  child: AppGradientButton(
                    label: 'Recommended Products',
                    onPressed: () => context.push('/products'),
                    minHeight: 40,
                    widthMode: AppGradientButtonWidth.fit,
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    borderRadius: 8,
                    fontSize: Theme.of(context).textTheme.labelLarge?.fontSize,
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

// ── Treatments virtualized SliverGrid ────────────────────────────────────────

class _TreatmentsSliverSection extends ConsumerWidget {
  const _TreatmentsSliverSection({
    required this.vm,
    required this.hPadding,
    required this.onCartChanged,
  });
  final RecommendedTreatmentViewModel vm;
  final double hPadding;
  final Future<void> Function() onCartChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartTreatmentIds = ref.watch(
      cartViewModelProvider.select(
        (c) => {for (final e in c.treatmentItems) e.treatment.id: e.quantity},
      ),
    );
    final isLandscape = AppLayout.isLandscape(context);
    final isMobile = AppLayout.isMobile(context);
    final crossAxisCount = isLandscape ? 3 : 2;
    final crossGap = isLandscape ? 36.r : 12.w;
    final mainGap = isLandscape ? 36.r : 12.h;
    // Mobile cards are narrower so they need a taller aspect ratio.
    // Slightly taller cards to prevent content overflow (chips + buttons).
    final childAspectRatio = isLandscape ? 0.56 : (isMobile ? 0.43 : 0.58);

    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: hPadding),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          mainAxisSpacing: mainGap,
          crossAxisSpacing: crossGap,
          childAspectRatio: childAspectRatio,
        ),
        delegate: SliverChildBuilderDelegate((context, index) {
          final treatment = vm.treatments[index];
          final quantity = cartTreatmentIds[treatment.id] ?? 0;
          final inCart = quantity > 0;
          return RepaintBoundary(
            child: _TreatmentCard(
              treatment: treatment,
              inCart: inCart,
              quantity: quantity,
              onAdd: () async {
                ref.read(cartViewModelProvider).addTreatment(treatment);
                await onCartChanged();
              },
              onQuantityChanged: (value) async {
                ref
                    .read(cartViewModelProvider)
                    .updateTreatmentQuantity(treatment.id, value);
                await onCartChanged();
              },
              onInfoTap: () =>
                  context.push('/treatment-detail', extra: treatment),
            ),
          );
        }, childCount: vm.treatments.length),
      ),
    );
  }
}

// ── Skeleton loader ─────────────────────────────────────────────────────────
class _TreatmentsSkeletonSliverSection extends StatelessWidget {
  const _TreatmentsSkeletonSliverSection({required this.hPadding});

  final double hPadding;

  @override
  Widget build(BuildContext context) {
    final isLandscape = AppLayout.isLandscape(context);
    final isMobile = AppLayout.isMobile(context);

    final crossAxisCount = isLandscape ? 3 : 2;
    final crossGap = isLandscape ? 36.r : 12.w;
    final mainGap = isLandscape ? 36.r : 12.h;
    final childAspectRatio = isLandscape ? 0.56 : (isMobile ? 0.43 : 0.58);

    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: hPadding),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          mainAxisSpacing: mainGap,
          crossAxisSpacing: crossGap,
          childAspectRatio: childAspectRatio,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) => const _TreatmentSkeletonCard(),
          childCount: 6,
        ),
      ),
    );
  }
}

class _TreatmentSkeletonCard extends StatelessWidget {
  const _TreatmentSkeletonCard();

  @override
  Widget build(BuildContext context) {
    return Skeletonizer(
      enabled: true,
      ignorePointers: true,
      effect: ShimmerEffect(
        baseColor: AppColors.textSecondary.withValues(alpha: 0.12),
        highlightColor: AppColors.textSecondary.withValues(alpha: 0.32),
      ),
      child: GlassSection(
        sigma: 8,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.max,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10.r),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final size = math.min(
                      constraints.maxWidth,
                      constraints.maxHeight,
                    );
                    return Center(child: Bone.square(size: size));
                  },
                ),
              ),
            ),
            SizedBox(height: 8.h),
            Bone.multiText(lines: 2, width: 120.w, fontSize: 14.sp),
            SizedBox(height: 6.h),
            Bone.text(width: 80.w, fontSize: 14.sp),
            SizedBox(height: 10.h),
            Bone.text(width: 90.w, fontSize: 12.sp),
            SizedBox(height: 6.h),
            Wrap(
              spacing: 6.w,
              runSpacing: 4.h,
              children: [
                Bone.square(size: 48.w, uniRadius: 8.r),
                Bone.square(size: 48.w, uniRadius: 8.r),
                Bone.square(size: 48.w, uniRadius: 8.r),
              ],
            ),
            SizedBox(height: 10.h),
            Bone.text(width: 70.w, fontSize: 12.sp),
            SizedBox(height: 6.h),
            Wrap(
              spacing: 6.w,
              runSpacing: 4.h,
              children: [
                Bone.square(size: 48.w, uniRadius: 8.r),
                Bone.square(size: 48.w, uniRadius: 8.r),
              ],
            ),
            const Spacer(),
            Bone.button(
              height: 36.h,
              width: 140.w,
              type: BoneButtonType.filled,
            ),
          ],
        ),
      ),
    );
  }
}

class _TreatmentCard extends StatelessWidget {
  const _TreatmentCard({
    required this.treatment,
    required this.inCart,
    required this.quantity,
    required this.onAdd,
    required this.onQuantityChanged,
    required this.onInfoTap,
  });

  final TreatmentModel treatment;
  final bool inCart;
  final int quantity;
  final VoidCallback onAdd;
  final ValueChanged<int> onQuantityChanged;
  final VoidCallback onInfoTap;

  @override
  Widget build(BuildContext context) {
    final discounted = treatment.hasDiscount;
    final discountBadge = _formatTreatmentDiscountBadge(treatment);

    return GlassSection(
      sigma: 8,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.max,
        children: [
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10.r),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: _TreatmentImage(treatment: treatment),
              ),
            ),
          ),
          SizedBox(height: 8.h),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  treatment.name,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              InkWell(
                onTap: onInfoTap,
                borderRadius: BorderRadius.circular(20.r),
                child: Padding(
                  padding: EdgeInsets.all(4.w),
                  child: Icon(
                    Icons.info_outline,
                    size: 18.sp,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          if (discountBadge != null) ...[
            SizedBox(height: 6.h),
            Align(
              alignment: Alignment.centerLeft,
              child: _DiscountBadge(text: discountBadge),
            ),
          ],
          SizedBox(height: 6.h),
          if (discounted)
            Row(
              children: [
                Text(
                  '₹${treatment.unitNetPrice}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.textSecondary.withValues(alpha: 0.65),
                        fontWeight: FontWeight.bold,
                        decoration: TextDecoration.lineThrough,
                        decorationThickness: 2,
                          decorationColor: Colors.red,
                      ),
                ),
                SizedBox(width: 8.w),
                Text(
                  '₹${treatment.unitSalePrice}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ],
            )
          else
            Text(
              '₹${treatment.unitNetPrice}',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.bold,
                  ),
            ),
          SizedBox(height: 10.h),
          Text(
            'Treats',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 4.h),
          Wrap(
            spacing: 6.w,
            runSpacing: 4.h,
            children: _limitedTagChips(
              context,
              title: 'Treats',
              items: treatment.treats,
            ),
          ),
          SizedBox(height: 6.h),
          Text(
            'Goals',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 4.h),
          Wrap(
            spacing: 6.w,
            runSpacing: 4.h,
            children: _limitedTagChips(
              context,
              title: 'Goals',
              items: treatment.goals,
            ),
          ),
          const Spacer(),
          if (inCart)
            _QuantitySelector(
              quantity: quantity,
              onChanged: onQuantityChanged,
            )
          else
            AppGradientButton(
              label: 'Add Treatment',
              onPressed: onAdd,
              iconPath: 'assets/images/treatment_icon.png',
              iconSize: 18,
              minHeight: 20,
              fontSize: 14,
              borderRadius: 10,
              widthMode: AppGradientButtonWidth.full,
            ),
        ],
      ),
    );
  }
}

class _DiscountBadge extends StatelessWidget {
  const _DiscountBadge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12.r),
        gradient: LinearGradient(
          colors: [
            AppColors.primary.withValues(alpha: 0.95),
            AppColors.primary.withValues(alpha: 0.75),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.local_offer_rounded,
            size: 14.sp,
            color: Colors.white,
          ),
          SizedBox(width: 4.w),
          Text(
            text,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                ),
          ),
        ],
      ),
    );
  }
}

String? _formatTreatmentDiscountBadge(TreatmentModel treatment) {
  if (!treatment.hasDiscount) return null;
  final d = treatment.discount;

  // Prefer React-style formatting based on discount value.
  if (d != null && d > 0) {
    if (d > 0 && d <= 1) return '${(d * 100).round()}% OFF';
    if (d > 1 && d <= 100) return '${d.round()}% OFF';
    return '₹${d.round()} OFF';
  }

  // Fallback: infer currency-off from slash.
  final sale = treatment.unitSalePrice;
  if (sale > 0 && sale < treatment.unitNetPrice) {
    final off = treatment.unitNetPrice - sale;
    return '₹$off OFF';
  }

  return null;
}

class _TreatmentImage extends StatelessWidget {
  const _TreatmentImage({required this.treatment});
  final TreatmentModel treatment;

  @override
  Widget build(BuildContext context) {
    final raw = treatment.imagePath.trim();
    final resolved = raw.startsWith('/')
        ? '${AppConfig.faceAnalysisBaseUrl.replaceAll(RegExp(r'/$'), '')}$raw'
        : raw;
    if (resolved.startsWith('http://') || resolved.startsWith('https://')) {
      return Image.network(
        resolved,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _fallback(),
      );
    }
    return Image.asset(
      treatment.imagePath,
      fit: BoxFit.cover,
      cacheWidth: 350,
      errorBuilder: (_, __, ___) => _fallback(),
    );
  }

  Widget _fallback() => Container(
    color: Colors.grey.shade300,
    child: Icon(Icons.face_retouching_natural, color: Colors.grey, size: 32.sp),
  );
}

class _QuantitySelector extends StatelessWidget {
  const _QuantitySelector({required this.quantity, required this.onChanged});

  final int quantity;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 12.w),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: _QtyButton(
              icon: Icons.remove,
              onTap: () => onChanged(quantity - 1),
            ),
          ),
          Expanded(
            flex: 2,
            child: Center(
              child: Text(
                '$quantity',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
          ),
          Expanded(
            child: _QtyButton(
              icon: Icons.add,
              onTap: () => onChanged(quantity + 1),
            ),
          ),
        ],
      ),
    );
  }
}

class _QtyButton extends StatelessWidget {
  const _QtyButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8.r),
        child: Container(
          padding: EdgeInsets.all(8.w),
          decoration: BoxDecoration(
            gradient: AppGradients.button,
            borderRadius: BorderRadius.circular(8.r),
          ),
          child: Icon(icon, size: 18.sp, color: Colors.white),
        ),
      ),
    );
  }
}
