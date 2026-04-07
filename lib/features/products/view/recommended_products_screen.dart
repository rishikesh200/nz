import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import 'package:nyufaz/core/config/app_config.dart';
import 'package:nyufaz/core/layout/app_layout.dart';
import 'package:nyufaz/core/providers/session_provider.dart';
import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/core/theme/app_gradients.dart';
import 'package:nyufaz/core/widgets/common/app_gradient_button.dart';
import 'package:nyufaz/core/widgets/common/app_page_scaffold.dart';
import 'package:nyufaz/core/widgets/common/glass_surface.dart';
import 'package:nyufaz/features/face_analysis/providers/face_analysis_provider.dart';
import 'package:nyufaz/features/appointment/providers/saloon_booking_api_provider.dart';
import 'package:nyufaz/features/cart/providers/cart_provider.dart';
import 'package:nyufaz/features/session_app_data/providers/session_app_data_providers.dart';
import 'package:nyufaz/features/products/models/product_model.dart';
import 'package:nyufaz/features/products/view_models/recommended_products_view_model.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// AI Recommended Products — Morning/Evening routine, grid of product cards, View cart.
class RecommendedProductsScreen extends ConsumerStatefulWidget {
  const RecommendedProductsScreen({super.key});

  @override
  ConsumerState<RecommendedProductsScreen> createState() =>
      _RecommendedProductsScreenState();
}

class _RecommendedProductsScreenState
    extends ConsumerState<RecommendedProductsScreen> {
  final RecommendedProductsViewModel _vm =
      RecommendedProductsViewModel.instance;
  bool _loadingProducts = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadProductsFromApi());
  }

  Future<void> _loadProductsFromApi() async {
    if (_loadingProducts) return;
    setState(() => _loadingProducts = true);
    final client = ref.read(faceAnalysisApiClientProvider);
    final session = ref.read(sessionProvider);
    final faceResult = ref.read(faceAnalysisResultProvider);
    final sid = (faceResult?.sessionId ?? session.skinAnalysisSessionId).trim();
    final token = session.appSessionToken.trim();
    if (sid.isEmpty) {
      if (mounted) setState(() => _loadingProducts = false);
      return;
    }

    final config = token.isEmpty
        ? null
        : await ref.read(suggestProductConfigProvider.future).catchError((_) => null);
    if (config != null && !config.productRecommendationsEnabled) {
      _vm.setProducts(morning: [], evening: []);
      if (mounted) setState(() => _loadingProducts = false);
      return;
    }

    final morningLimit = config?.morningProductSlotLimit() ?? 4;
    final eveningLimit = config?.eveningProductSlotLimit() ?? 4;
    final organizationId = config?.organizationId;
    final psl = config?.productSuggestLimit;
    final globalCap = (psl != null && psl >= 1) ? psl : null;

    final stored = await client.fetchStoredProducts(
      sessionId: sid,
      appSessionToken: token.isEmpty ? null : token,
      organizationId: organizationId,
    );
    if (stored != null && !stored.isEmpty) {
      _vm.setProducts(
        morning: stored.morning.take(morningLimit).toList(),
        evening: stored.evening.take(eveningLimit).toList(),
      );
      if (mounted) setState(() => _loadingProducts = false);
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
      final recommended = await client.recommendProducts(
        sessionId: sid,
        finalSkinScore: score.finalSkinScore,
        skinGrade: (score.grade ?? 'Transitioning').trim(),
        conditionScores: condScores,
        detectedConditions: detections,
        age: int.tryParse(session.customerAge.trim()),
        skinType: session.customerSkinType.trim().isEmpty
            ? null
            : session.customerSkinType.trim(),
        appSessionToken: token.isEmpty ? null : token,
        productSuggestLimit: globalCap,
        morningCount: morningLimit,
        eveningCount: eveningLimit,
        organizationId: organizationId,
      );
      if (recommended != null && !recommended.isEmpty) {
        _vm.setProducts(
          morning: recommended.morning.take(morningLimit).toList(),
          evening: recommended.evening.take(eveningLimit).toList(),
        );
      }
    }
    if (mounted) setState(() => _loadingProducts = false);
  }

  Future<void> _syncProductCartToBackend() async {
    final session = ref.read(sessionProvider);
    final sid = session.skinAnalysisSessionId.trim();
    if (sid.isEmpty) return;
    final cart = ref.read(cartViewModelProvider);
    final payload = <ProductModel, int>{
      for (final item in cart.items) item.product: item.quantity,
    };
    try {
      await ref.read(saloonBookingApiClientProvider).saveCartProducts(
            sessionId: sid,
            appSessionToken: session.appSessionToken,
            products: payload,
          );
    } catch (_) {
      // Best-effort parity with React: UI stays responsive even if save fails.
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
        !suggestCfg.productRecommendationsEnabled) {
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
                        'Product recommendations are not enabled for this session.',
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
                        borderRadius: 8.r,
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

    final screenWidth = MediaQuery.sizeOf(context).width;
    final pagePadding = AppLayout.pagePadding(context);
    final hPadding = math.max(
      pagePadding.left,
      (screenWidth - AppLayout.contentMaxWidth(context)) / 2,
    );

    return AppPageScaffold(
      slivers: [
        // ── Header ───────────────────────────────────────────────────────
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
                  'AI Recommended Products',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 16.h),
                GlassSection(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Expanded(
                        child: SelectableGlassChipWithIcon(
                          label: 'Morning',
                          iconPath: 'assets/images/morning_icon.png',
                          selected: _vm.selectedRoutineIndex == 0,
                          onTap: () => setState(() => _vm.selectRoutine(0)),
                        ),
                      ),
                      SizedBox(width: 12.w),
                      Expanded(
                        child: SelectableGlassChipWithIcon(
                          label: 'Evening',
                          iconPath: 'assets/images/evening_icon.png',
                          selected: _vm.selectedRoutineIndex == 1,
                          onTap: () => setState(() => _vm.selectRoutine(1)),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 16.h),
                if (_loadingProducts)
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
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'We Found Best ${_vm.resultsCount} Results',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                    AppGradientButton(
                      label:
                          'View cart ${cartCount > 0 ? '$cartCount+' : '0'}',
                      onPressed: () => context.push('/cart'),
                      minHeight: 40,
                      widthMode: AppGradientButtonWidth.fit,
                      borderRadius: 8.r,
                      padding: EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 8,
                      ),
                      fontSize:
                          Theme.of(context).textTheme.bodyLarge?.fontSize ??
                          14.sp,
                    ),
                  ],
                ),
                SizedBox(height: 16.h),
              ],
            ),
          ),
        ),

        // ── Products virtualized grid ─────────────────────────────────────
        _loadingProducts
            ? _ProductsSkeletonSliverGrid(hPadding: hPadding)
            : _ProductsSliverGrid(
                vm: _vm,
                hPadding: hPadding,
                onCartChanged: _syncProductCartToBackend,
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
                SizedBox(height: 24),
                Align(
                  alignment: Alignment.centerRight,
                  child: AppGradientButton(
                    label:
                        'Proceed to Checkout ( ${cartCount > 0 ? '$cartCount+' : '0'} )',
                    onPressed: () => context.push('/cart'),
                    minHeight: 40,
                    widthMode: AppGradientButtonWidth.fit,
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    borderRadius: 8.r,
                    fontSize:
                        Theme.of(context).textTheme.bodyLarge?.fontSize ??
                        14.sp,
                  ),
                ),
                SizedBox(height: 80.h),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ── Products virtualized SliverGrid ──────────────────────────────────────────

class _ProductsSliverGrid extends ConsumerWidget {
  const _ProductsSliverGrid({
    required this.vm,
    required this.hPadding,
    required this.onCartChanged,
  });
  final RecommendedProductsViewModel vm;
  final double hPadding;
  final Future<void> Function() onCartChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartQtyById = ref.watch(
      cartViewModelProvider.select(
        (c) => {for (final e in c.items) e.product.id: e.quantity},
      ),
    );

    final isMobile = AppLayout.isMobile(context);
    // 3 columns on tablet (wide cards), 2 columns on phone (avoids cramping).
    final crossAxisCount = isMobile ? 2 : 3;
    // Slightly taller cards to prevent content overflow (tags + button).
    final childAspectRatio = isMobile ? 0.55 : 0.49;

    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: hPadding),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          mainAxisSpacing: 12.h,
          crossAxisSpacing: 12.w,
          childAspectRatio: childAspectRatio,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final product = vm.products[index];
            final qty = cartQtyById[product.id];
            return RepaintBoundary(
              child: _ProductCard(
                product: product,
                quantityInCart: qty,
                onAddToCart: () async {
                  ref.read(cartViewModelProvider).addProduct(product);
                  await onCartChanged();
                },
                onUpdateQuantity: (q) async {
                  ref.read(cartViewModelProvider).updateQuantity(product.id, q);
                  await onCartChanged();
                },
                onInfoTap: () =>
                    context.push('/product-detail', extra: product),
              ),
            );
          },
          childCount: vm.products.length,
        ),
      ),
    );
  }
}

// ── Skeleton loader ─────────────────────────────────────────────────────────
class _ProductsSkeletonSliverGrid extends StatelessWidget {
  const _ProductsSkeletonSliverGrid({required this.hPadding});

  final double hPadding;

  @override
  Widget build(BuildContext context) {
    final isMobile = AppLayout.isMobile(context);
    final crossAxisCount = isMobile ? 2 : 3;
    final childAspectRatio = isMobile ? 0.55 : 0.49;

    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: hPadding),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: crossAxisCount,
          mainAxisSpacing: 12.h,
          crossAxisSpacing: 12.w,
          childAspectRatio: childAspectRatio,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) => const _ProductSkeletonCard(),
          childCount: 6,
        ),
      ),
    );
  }
}

class _ProductSkeletonCard extends StatelessWidget {
  const _ProductSkeletonCard();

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
            Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8.r),
                child: Bone.circle(size: 56.w),
              ),
            ),
            SizedBox(height: 8.h),
            Bone.multiText(
              lines: 2,
              width: 110.w,
              fontSize: 14.sp,
            ),
            SizedBox(height: 8.h),
            Bone.text(width: 70.w, fontSize: 14.sp),
            SizedBox(height: 8.h),
            Bone.text(width: 54.w, fontSize: 12.sp),
            SizedBox(height: 4.h),
            Wrap(
              spacing: 6.w,
              runSpacing: 4.h,
              children: [
                Bone.square(size: 40.w, uniRadius: 8.r),
                Bone.square(size: 40.w, uniRadius: 8.r),
                Bone.square(size: 40.w, uniRadius: 8.r),
              ],
            ),
            SizedBox(height: 10.h),
            Bone.text(width: 54.w, fontSize: 12.sp),
            SizedBox(height: 4.h),
            Wrap(
              spacing: 6.w,
              runSpacing: 4.h,
              children: [
                Bone.square(size: 40.w, uniRadius: 8.r),
                Bone.square(size: 40.w, uniRadius: 8.r),
              ],
            ),
            const Spacer(),
            Bone.button(
              height: 30.h,
              width: 120.w,
              type: BoneButtonType.filled,
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.quantityInCart,
    required this.onAddToCart,
    required this.onUpdateQuantity,
    required this.onInfoTap,
  });

  final ProductModel product;
  final int? quantityInCart;
  final VoidCallback onAddToCart;
  final void Function(int) onUpdateQuantity;
  final VoidCallback onInfoTap;

  @override
  Widget build(BuildContext context) {
    final inCart = quantityInCart != null && quantityInCart! > 0;
    final discounted = product.hasDiscount;
    final discountBadge = _formatProductDiscountBadge(product);

    return GlassSection(
      sigma: 8,
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.max,
            children: [
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8.r),
                  child: _ProductImage(product: product),
                ),
              ),
              SizedBox(height: 8.h),
              Divider(
                color: Colors.grey,
                thickness: 1,
                height: 20, // space above & below
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 8.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                product.name,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(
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
                        const SizedBox(height: 4),
                        if (discounted)
                          Row(
                            children: [
                              Text(
                                '₹${product.unitNetPrice}',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(
                                      color: AppColors.textSecondary
                                          .withValues(alpha: 0.65),
                                      fontWeight: FontWeight.bold,
                                      decoration: TextDecoration.lineThrough,
                                      decorationThickness: 2,
                                      decorationColor: Colors.red,
                                    ),
                              ),
                              SizedBox(width: 8.w),
                              Text(
                                '₹${product.unitSalePrice}',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(
                                      color: AppColors.textSecondary,
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                            ],
                          )
                        else
                          Text(
                            '₹${product.unitNetPrice}',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: 8.h),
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
                children: product.treats.map((t) => _TagChip(label: t)).toList(),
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
                children: product.goals.map((g) => _TagChip(label: g)).toList(),
              ),
              const Spacer(),
              if (inCart)
                _QuantitySelector(
                  quantity: quantityInCart!,
                  onChanged: onUpdateQuantity,
                )
              else
                AppGradientButton(
                  label: 'Add a cart',
                  onPressed: onAddToCart,
                  iconPath: 'assets/images/summary/Recommend_Products_icon.png',
                  iconSize: 18,
                  minHeight: 20,
                  fontSize: 14,
                  borderRadius: 10,
                  widthMode: AppGradientButtonWidth.full,
                ),
            ],
          ),
          if (discountBadge != null)
            Positioned(
              top: 12.h,
              right: 12.w,
              child: _DiscountBadge(text: discountBadge),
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
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
      decoration: BoxDecoration(
        color: AppColors.accentOrange.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(999.r),
        border: Border.all(
          color: AppColors.accentOrange.withValues(alpha: 0.55),
          width: 1,
        ),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.accentOrange,
              fontWeight: FontWeight.w800,
            ),
      ),
    );
  }
}

String? _formatProductDiscountBadge(ProductModel product) {
  if (!product.hasDiscount) return null;
  final d = product.discount;

  // Prefer React-style formatting based on discount value.
  if (d != null && d > 0) {
    if (d > 0 && d <= 1) return '${(d * 100).round()}% OFF';
    if (d > 1 && d <= 100) return '${d.round()}% OFF';
    return '₹${d.round()} OFF';
  }

  // Fallback badge if discount is missing but we can infer slash amount.
  final sale = product.salePrice;
  if (sale != null && sale > 0 && sale < product.price) {
    final off = product.price - sale;
    return '₹$off OFF';
  }
  return null;
}

class _TagChip extends StatelessWidget {
  const _TagChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return GlassTagChip(label: label);
  }
}

class _ProductImage extends StatelessWidget {
  const _ProductImage({required this.product});
  final ProductModel product;

  @override
  Widget build(BuildContext context) {
    final raw = (product.imageUrl ?? '').trim();
    final resolved = raw.startsWith('/')
        ? '${AppConfig.faceAnalysisBaseUrl.replaceAll(RegExp(r'/$'), '')}$raw'
        : raw;
    if (resolved.isNotEmpty && (resolved.startsWith('http://') || resolved.startsWith('https://'))) {
      return Image.network(
        resolved,
        width: 56.w,
        height: 56.w,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _fallback(),
      );
    }
    return Image.asset(
      product.imagePath,
      width: 56.w,
      height: 56.w,
      fit: BoxFit.cover,
      cacheWidth: 56,
      cacheHeight: 56,
      errorBuilder: (_, __, ___) => _fallback(),
    );
  }

  Widget _fallback() => Container(
        width: 56.w,
        height: 56.w,
        color: Colors.grey.shade300,
        child: const Icon(Icons.image, color: Colors.grey),
      );
}

class _QuantitySelector extends StatelessWidget {
  const _QuantitySelector({required this.quantity, required this.onChanged});

  final int quantity;
  final void Function(int) onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _QtyButton(icon: Icons.remove, onTap: () => onChanged(quantity - 1)),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 12.w),
          child: Text(
            '$quantity',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        _QtyButton(icon: Icons.add, onTap: () => onChanged(quantity + 1)),
      ],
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
