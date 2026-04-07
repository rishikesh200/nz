import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import 'package:nyufaz/core/layout/app_layout.dart';
import 'package:nyufaz/core/providers/session_provider.dart';
import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/core/widgets/common/app_gradient_button.dart';
import 'package:nyufaz/core/widgets/common/app_page_scaffold.dart';
import 'package:nyufaz/core/widgets/common/glass_surface.dart';
import 'package:nyufaz/features/appointment/providers/saloon_booking_api_provider.dart';
import 'package:nyufaz/features/cart/models/cart_item_model.dart';
import 'package:nyufaz/features/cart/models/cart_package_item_model.dart';
import 'package:nyufaz/features/cart/models/cart_treatment_item_model.dart';
import 'package:nyufaz/features/cart/providers/cart_provider.dart';
import 'package:nyufaz/features/face_analysis/services/skin_analysis_session_flow.dart';
import 'package:nyufaz/features/cart/view_models/cart_view_model.dart';
import 'package:nyufaz/features/customer_info/providers/customers_provider.dart';
import 'package:nyufaz/features/orders/models/order_model.dart';
import 'package:nyufaz/features/orders/providers/orders_provider.dart';
import 'package:nyufaz/features/products/models/product_model.dart';
import 'package:nyufaz/features/treatments/models/treatment_model.dart';

/// My Cart — packages/treatments (no qty), products (with qty), coupons, order total.
class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key});

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  final _couponController = TextEditingController();

  Future<void> _syncCartProductsToBackend() async {
    final cart = ref.read(cartViewModelProvider);
    if (cart.productItems.isEmpty) return;

    final session = ref.read(sessionProvider);
    final sid = session.skinAnalysisSessionId.trim();
    if (sid.isEmpty) return;

    final payload = <ProductModel, int>{};
    for (final item in cart.productItems) {
      payload[item.product] = item.quantity;
    }

    try {
      await ref.read(saloonBookingApiClientProvider).saveCartProducts(
            sessionId: sid,
            appSessionToken: session.appSessionToken,
            products: payload,
          );
    } catch (_) {
      // Best-effort parity with React: cart UX should not stall.
    }
  }

  Future<void> _syncCartTreatmentsToBackend() async {
    final cart = ref.read(cartViewModelProvider);
    if (cart.treatmentItems.isEmpty) return;

    final session = ref.read(sessionProvider);
    final sid = session.skinAnalysisSessionId.trim();
    if (sid.isEmpty) return;

    final payload = <TreatmentModel, int>{};
    for (final item in cart.treatmentItems) {
      payload[item.treatment] = item.quantity;
    }

    try {
      await ref.read(saloonBookingApiClientProvider).saveCartTreatments(
            sessionId: sid,
            appSessionToken: session.appSessionToken,
            treatments: payload,
          );
    } catch (_) {
      // Best-effort parity with React: cart UX should not stall.
    }
  }

  void _scheduleSyncProducts() => unawaited(_syncCartProductsToBackend());
  void _scheduleSyncTreatments() => unawaited(_syncCartTreatmentsToBackend());

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _couponController.dispose();
    super.dispose();
  }

  Future<void> _onCheckout() async {
    final cart = ref.read(cartViewModelProvider);
    final session = ref.read(sessionProvider);

    if (cart.itemCount == 0) return;

    final sid = session.skinAnalysisSessionId.trim();
    if (sid.isNotEmpty) {
      final api = ref.read(saloonBookingApiClientProvider);
      try {
        if (cart.treatmentItems.isNotEmpty) {
          await api.savePlacedOrderTreatments(
            sessionId: sid,
            appSessionToken: session.appSessionToken,
            treatments: {
              for (final item in cart.treatmentItems) item.treatment: item.quantity,
            },
          );
        }
        if (cart.productItems.isNotEmpty) {
          await api.savePlacedOrderProducts(
            sessionId: sid,
            appSessionToken: session.appSessionToken,
            products: {
              for (final item in cart.productItems) item.product: item.quantity,
            },
          );
        }
      } catch (_) {
        // Tracking save should not block checkout UX.
      }
    }

    final orderId = DateTime.now().millisecondsSinceEpoch.toString();
    final order = OrderModel(
      id: orderId,
      createdAt: DateTime.now(),
      productItems: List.from(cart.productItems),
      treatmentItems: List.from(cart.treatmentItems),
      packageItems: List.from(cart.packageItems),
      // React CombinedCheckoutModal doesn't show/apply coupon in the same way;
      // keep order totals aligned with the sale-price grand total.
      couponDiscount: 0,
      subTotal: cart.subTotal,
      tax: 0,
      totalPayable: cart.subTotal,
      customerName: session.customerName,
      customerGender: session.customerGender,
      customerSkinType: session.customerSkinType,
      customerAge: session.customerAge,
      stylistId: '',
    );

    ref.read(ordersProvider.notifier).addOrder(order);
    ref.read(customersProvider.notifier).addFromSession(
          name: session.customerName,
          phone: session.customerPhone,
          email: session.customerEmail,
        );
    cart.clearCart();
    clearSalonCustomerSession(ref);

    if (!mounted) return;
    context.push('/order-confirmation', extra: order);
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartViewModelProvider);
    final isEmpty = cart.itemCount == 0;

    // React checkout shows a "You save" line (net - discounted grand total).
    final netSubTotal = cart.productItems.fold<int>(
          0,
          (s, e) => s + (e.product.unitNetPrice * e.quantity),
        ) +
        cart.treatmentItems.fold<int>(
          0,
          (s, e) => s + (e.treatment.unitNetPrice * e.quantity),
        ) +
        cart.packageItems.fold<int>(
          0,
          (s, e) => s + e.lineTotal, // packages don't have sale/net split
        );
    final youSave = netSubTotal > cart.subTotal ? netSubTotal - cart.subTotal : 0;
    final alignedTotalPayable = cart.subTotal;

    return AppPageScaffold(
      child: Padding(
        padding: AppLayout.pagePadding(context),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: AppLayout.contentMaxWidth(context),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Align(
                //   alignment: Alignment.topRight,
                //   child: AppGradientButton(
                //     label: '',
                //     onPressed: () => context.go('/'),
                //     borderRadius: 10,
                //     padding: const EdgeInsets.symmetric(
                //       horizontal: 5,
                //       vertical: 5,
                //     ),
                //     trailingIcon: Icons.home_rounded,
                //     trailingIconSize: 30,
                //   ),
                // ),
                // SizedBox(height: 16),
                Text(
                  'My Cart',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 20.h),

                // ── empty state ─────────────────────────────────────────
                if (isEmpty) ...[
                  _EmptyCartState(),
                  SizedBox(height: 32.h),
                ] else ...[
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final isWide = constraints.maxWidth > 600;
                      final cartSections = Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (cart.packageItems.isNotEmpty) ...[
                            _PackagesCartSection(
                              items: cart.packageItems,
                              cart: cart,
                            ),
                            SizedBox(height: 16.h),
                          ],
                          if (cart.treatmentItems.isNotEmpty) ...[
                            _TreatmentsCartSection(
                              items: cart.treatmentItems,
                              cart: cart,
                              onCartChanged: _scheduleSyncTreatments,
                            ),
                            SizedBox(height: 16.h),
                          ],
                          if (cart.productItems.isNotEmpty) ...[
                            _CartInfoSection(
                              items: cart.productItems,
                              cart: cart,
                              onCartChanged: _scheduleSyncProducts,
                            ),
                          ],
                        ],
                      );

                      if (isWide) {
                        // Keep the right column compact even on very wide screens.
                        // Avoid `.w` here because it can inflate the sidebar in landscape/web/desktop.
                        const sideColumnWidth = 260.0;
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 2, child: cartSections),
                            SizedBox(
                              width: AppLayout.isLandscape(context) ? 25 : 16.r,
                            ),
                            SizedBox(
                              width: sideColumnWidth,
                              child: Column(
                                children: [
                                  _CouponsSection(
                                    onApply: () => ref
                                        .read(cartViewModelProvider)
                                        .applyCoupon(250),
                                    couponController: _couponController,
                                  ),
                                  SizedBox(height: 16.h),
                                  _OrderTotalSection(
                                    subTotal: cart.subTotal,
                                    youSave: youSave,
                                    couponDiscount: 0,
                                    tax: 0,
                                    totalPayable: alignedTotalPayable,
                                    onCheckout: _onCheckout,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      }
                      return Column(
                        children: [
                          cartSections,
                          SizedBox(height: 16.h),
                          _CouponsSection(
                            onApply: () => ref
                                .read(cartViewModelProvider)
                                .applyCoupon(250),
                            couponController: _couponController,
                          ),
                          SizedBox(height: 16.h),
                          _OrderTotalSection(
                            subTotal: cart.subTotal,
                            youSave: youSave,
                            couponDiscount: 0,
                            tax: 0,
                            totalPayable: alignedTotalPayable,
                            onCheckout: _onCheckout,
                          ),
                        ],
                      );
                    },
                  ),
                ],

                // ── Recommended Products button ──────────────────────────
                SizedBox(height: 32.h),
                Divider(color: Colors.white24, height: 1),
                SizedBox(height: 20.h),
                Text(
                  'Looking for more?',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 12.h),
                Align(
                  alignment: Alignment.center,
                  child: AppGradientButton(
                    label: 'Recommended Products',
                    onPressed: () => context.push('/products'),
                    iconPath:
                        'assets/images/summary/Recommend_Products_icon.png',
                    minHeight: 52,
                    fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
                    widthMode: AppGradientButtonWidth.fit,
                    borderRadius: 10.r,
                    padding: EdgeInsets.symmetric(horizontal: 73, vertical: 10),
                  ),
                ),
                SizedBox(height: 18.h),
                Align(
                  alignment: Alignment.center,
                  child: IntrinsicWidth(
                    child: GlassButton(
                      text: 'Recommended Treatments',
                      onTap: () => context.push('/treatments'),
                      radius: 10.r,
                      padding: EdgeInsets.symmetric(
                        horizontal: 73,
                        vertical: 13,
                      ),
                    ),
                  ),
                ),
                SizedBox(height: 80.h),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Empty State ───────────────────────────────────────────────────────────────

class _EmptyCartState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return GlassSection(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(height: 16.h),
          Icon(
            Icons.shopping_cart_outlined,
            size: 64.sp,
            color: Colors.white54,
          ),
          SizedBox(height: 16.h),
          Text(
            'Nothing selected yet',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 8.h),
          Text(
            'Browse products and treatments to add them here',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textPrimary),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 16.h),
        ],
      ),
    );
  }
}

// ── Shared table helpers ──────────────────────────────────────────────────────

/// Header row used by all three cart table sections.
class _TableHeader extends StatelessWidget {
  const _TableHeader({required this.columns});
  final List<_ColDef> columns;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(
      color: AppColors.textPrimary,
      fontWeight: FontWeight.w600,
    );
    return Column(
      children: [
        Row(
          children: columns
              .map(
                (c) => c.flex > 0
                    ? Expanded(
                        flex: c.flex,
                        child: Text(
                          c.label,
                          style: style,
                          textAlign: c.align ?? TextAlign.start,
                        ),
                      )
                    : SizedBox(
                        width: c.fixedWidth,
                        child: Text(
                          c.label,
                          style: style,
                          textAlign: c.align ?? TextAlign.center,
                        ),
                      ),
              )
              .toList(),
        ),
        SizedBox(height: 6.h),
        Divider(color: Colors.white24, height: 1),
      ],
    );
  }
}

class _ColDef {
  const _ColDef(this.label, {this.flex = 1, this.fixedWidth, this.align});
  final String label;
  final int flex;
  final double? fixedWidth;
  final TextAlign? align;
}

/// Qty +/- mini button.
class _QtyBtn extends StatelessWidget {
  const _QtyBtn({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = icon == Icons.add
        ? '+'
        : icon == Icons.remove
        ? '−'
        : '•';
    return SizedBox(
      width: 32.r,
      child: AppGradientButton(
        label: label,
        onPressed: onTap,
        minHeight: 28,
        padding: EdgeInsets.symmetric(horizontal: 0, vertical: 0),
        fontSize: Theme.of(context).textTheme.bodyMedium?.fontSize,
        borderRadius: 6.r,
        widthMode: AppGradientButtonWidth.full,
      ),
    );
  }
}

class _RemoveXBtn extends StatelessWidget {
  const _RemoveXBtn({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 5),
      child: AppGradientButton(
        label: 'X',
        onPressed: onTap,
        minHeight: 30,
        padding: EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        fontSize: Theme.of(context).textTheme.bodySmall?.fontSize,
        borderRadius: 4,
        widthMode: AppGradientButtonWidth.full,
      ),
    );
  }
}

// ── Packages cart section ─────────────────────────────────────────────────────

class _PackagesCartSection extends StatelessWidget {
  const _PackagesCartSection({required this.items, required this.cart});
  final List<CartPackageItemModel> items;
  final CartViewModel cart;

  static const _cols = [
    _ColDef('Package', flex: 3),
    _ColDef('Slot', flex: 3),
    _ColDef('Price', flex: 2, align: TextAlign.end),
    _ColDef('', fixedWidth: 36, flex: 0),
  ];

  @override
  Widget build(BuildContext context) {
    final bodyStyle = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: AppColors.textPrimary);
    final subStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: AppColors.textPrimary.withValues(alpha: 0.7),
      fontWeight: FontWeight.w700,
    );

    return GlassSection(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Packages (${items.length})',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 10.h),
          _TableHeader(columns: _cols),
          ...items.map((item) {
            final slot = item.bookedSlot;
            return Column(
              children: [
                SizedBox(height: 10.h),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Package name
                    Expanded(
                      flex: 3,
                      child: Text(
                        item.package.name,
                        style: bodyStyle?.copyWith(fontWeight: FontWeight.w600),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    // Slot
                    Expanded(
                      flex: 3,
                      child: slot != null
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.calendar_today_outlined,
                                      size: 11.sp,
                                      color: AppColors.textPrimary,
                                    ),
                                    SizedBox(width: 3.w),
                                    Flexible(
                                      child: Text(
                                        '${slot.day}, ${slot.date}',
                                        style: subStyle,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  slot.timeSlot,
                                  style: subStyle,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            )
                          : Row(
                              children: [
                                Icon(
                                  Icons.schedule_outlined,
                                  size: 11.sp,
                                  color: AppColors.primary,
                                ),
                                SizedBox(width: 3.w),
                                Text(
                                  'No slot',
                                  style: subStyle?.copyWith(
                                    color: AppColors.primary,
                                  ),
                                ),
                              ],
                            ),
                    ),
                    // Price (= total since qty=1)
                    Expanded(
                      flex: 2,
                      child: Text(
                        '₹${item.package.price}',
                        style: bodyStyle?.copyWith(fontWeight: FontWeight.bold),
                        textAlign: TextAlign.end,
                      ),
                    ),
                    // Remove
                    _RemoveXBtn(
                      onTap: () => cart.removePackage(item.package.id),
                    ),
                  ],
                ),
                Divider(color: Colors.white12, height: 12.h),
              ],
            );
          }),
        ],
      ),
    );
  }
}

// ── Treatments cart section ───────────────────────────────────────────────────

class _TreatmentsCartSection extends StatelessWidget {
  const _TreatmentsCartSection({
    required this.items,
    required this.cart,
    required this.onCartChanged,
  });
  final List<CartTreatmentItemModel> items;
  final CartViewModel cart;
  final void Function() onCartChanged;

  static const _cols = [
    _ColDef('Treatment Details', flex: 3),
    _ColDef('Qty', flex: 2, align: TextAlign.center),
    _ColDef('Price', flex: 2, align: TextAlign.end),
    _ColDef('Total', flex: 2, align: TextAlign.end),
    _ColDef('', fixedWidth: 36, flex: 0),
  ];

  @override
  Widget build(BuildContext context) {
    final bodyStyle = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: AppColors.textPrimary);
    final rows = <Widget>[];
    for (final item in items) {
      rows.add(
        Column(
          children: [
            SizedBox(height: 10.h),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 3,
                  child: Text(
                    item.treatment.name,
                    style: bodyStyle?.copyWith(fontWeight: FontWeight.w600),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _QtyBtn(
                        icon: Icons.remove,
                        onTap: () {
                          cart.updateTreatmentQuantity(
                            item.treatment.id,
                            item.quantity - 1,
                          );
                          onCartChanged();
                        },
                      ),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6.w),
                        child: Text(
                          '${item.quantity}',
                          style: bodyStyle,
                        ),
                      ),
                      _QtyBtn(
                        icon: Icons.add,
                        onTap: () {
                          cart.updateTreatmentQuantity(
                            item.treatment.id,
                            item.quantity + 1,
                          );
                          onCartChanged();
                        },
                      ),
                    ],
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    '₹${item.treatment.unitSalePrice}',
                    style: bodyStyle?.copyWith(fontWeight: FontWeight.bold),
                    textAlign: TextAlign.end,
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    '₹${item.lineTotal}',
                    style: bodyStyle?.copyWith(fontWeight: FontWeight.bold),
                    textAlign: TextAlign.end,
                  ),
                ),
                _RemoveXBtn(
                  onTap: () {
                    cart.removeTreatment(item.treatment.id);
                    onCartChanged();
                  },
                ),
              ],
            ),
            Divider(color: Colors.white12, height: 12.h),
          ],
        ),
      );
    }

    return GlassSection(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Treatments (${items.length})',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 10.h),
          _TableHeader(columns: _cols),
          ...rows,
        ],
      ),
    );
  }
}

// ── Products cart section (with qty +/- and Total column) ────────────────────

class _CartInfoSection extends StatelessWidget {
  const _CartInfoSection({
    required this.items,
    required this.cart,
    required this.onCartChanged,
  });
  final List<CartItemModel> items;
  final CartViewModel cart;
  final void Function() onCartChanged;

  static const _cols = [
    _ColDef('Product Details', flex: 3),
    _ColDef('Qty', flex: 2, align: TextAlign.center),
    _ColDef('Price', flex: 2, align: TextAlign.end),
    _ColDef('Total', flex: 2, align: TextAlign.end),
    _ColDef('', fixedWidth: 36, flex: 0),
  ];

  @override
  Widget build(BuildContext context) {
    final bodyStyle = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: AppColors.textPrimary);

    return GlassSection(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Products (${items.length})',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 10.h),
          _TableHeader(columns: _cols),
          ...items.map((item) {
            return Column(
              children: [
                SizedBox(height: 10.h),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Product details
                    Expanded(
                      flex: 3,
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6.r),
                            child: Image.asset(
                              item.product.imagePath,
                              width: 36.w,
                              height: 36.w,
                              fit: BoxFit.cover,
                              cacheWidth: 36,
                              cacheHeight: 36,
                              errorBuilder: (_, __, ___) => SizedBox(
                                width: 36.w,
                                height: 36.w,
                                child: Icon(
                                  Icons.image,
                                  color: Colors.grey,
                                  size: 18.sp,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(width: 8.w),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  item.product.name,
                                  style: bodyStyle?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  item.product.subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: AppColors.textPrimary,
                                        fontSize: 11.sp,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Qty
                    Expanded(
                      flex: 2,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _QtyBtn(
                            icon: Icons.remove,
                            onTap: () {
                              cart.updateQuantity(
                                item.product.id,
                                item.quantity - 1,
                              );
                              onCartChanged();
                            },
                          ),
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: 6.w),
                            child: Text('${item.quantity}', style: bodyStyle),
                          ),
                          _QtyBtn(
                            icon: Icons.add,
                            onTap: () {
                              cart.updateQuantity(
                                item.product.id,
                                item.quantity + 1,
                              );
                              onCartChanged();
                            },
                          ),
                        ],
                      ),
                    ),
                    // Unit price
                    Expanded(
                      flex: 2,
                      child: Text(
                        '₹${item.product.price}',
                        style: bodyStyle,
                        textAlign: TextAlign.end,
                      ),
                    ),
                    // Total
                    Expanded(
                      flex: 2,
                      child: Text(
                        '₹${item.lineTotal}',
                        style: bodyStyle?.copyWith(fontWeight: FontWeight.bold),
                        textAlign: TextAlign.end,
                      ),
                    ),
                    // Remove
                    _RemoveXBtn(
                      onTap: () {
                        cart.removeProduct(item.product.id);
                        onCartChanged();
                      },
                    ),
                  ],
                ),
                Divider(color: Colors.white12, height: 12.h),
              ],
            );
          }),
        ],
      ),
    );
  }
}

// ── Coupons ───────────────────────────────────────────────────────────────────

class _CouponsSection extends StatelessWidget {
  const _CouponsSection({
    required this.onApply,
    required this.couponController,
  });

  final VoidCallback onApply;
  final TextEditingController couponController;

  @override
  Widget build(BuildContext context) {
    return GlassSection(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Coupons',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              AppGradientButton(
                label: 'Get Coupons',
                onPressed: () {},
                minHeight: 30,
                padding: EdgeInsets.symmetric(horizontal: 13, vertical: 4),
                fontSize: Theme.of(context).textTheme.bodySmall?.fontSize,
                borderRadius: 7.r,
                widthMode: AppGradientButtonWidth.fit,
              ),
            ],
          ),
          SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: GlassInput(
                  hint: 'Enter here..',
                  controller: couponController,
                  radius: 10.r,
                  fontSize: Theme.of(context).textTheme.bodySmall?.fontSize,
                  contentPadding: EdgeInsets.symmetric(
                    vertical: 7.h,
                    horizontal: 6.w,
                  ),
                  padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 2.h),
                ),
              ),
              SizedBox(width: 12.w),
              AppGradientButton(
                label: 'Apply',
                onPressed: onApply,
                minHeight: 30,
                padding: EdgeInsets.symmetric(horizontal: 13.w, vertical: 4.h),
                fontSize: Theme.of(context).textTheme.bodySmall?.fontSize,
                borderRadius: 7.r,
                widthMode: AppGradientButtonWidth.fit,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Order Total ───────────────────────────────────────────────────────────────

class _OrderTotalSection extends StatelessWidget {
  const _OrderTotalSection({
    required this.subTotal,
    required this.youSave,
    required this.couponDiscount,
    required this.tax,
    required this.totalPayable,
    required this.onCheckout,
  });

  final int subTotal;
  final int youSave;
  final int couponDiscount;
  final int tax;
  final int totalPayable;
  final VoidCallback onCheckout;

  @override
  Widget build(BuildContext context) {
    return GlassSection(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Order Total',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 12.h),
          _TotalRow(label: 'Sub Total', value: '₹$subTotal'),
          if (youSave > 0) _TotalRow(label: 'You save', value: '₹$youSave'),
          if (couponDiscount > 0) _TotalRow(label: 'Coupon', value: '- ₹$couponDiscount'),
          if (tax > 0) _TotalRow(label: 'Tax (10%)', value: '₹$tax'),
          Divider(color: Colors.white24, height: 20.h),
          _TotalRow(
            label: 'Total Payable',
            value: '₹$totalPayable',
            bold: true,
          ),
          SizedBox(height: 16.h),
          AppGradientButton(
            label: 'Confirm Order',
            onPressed: onCheckout,
            minHeight: 48,
            padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
            borderRadius: 9.r,
            widthMode: AppGradientButtonWidth.full,
          ),
        ],
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({
    required this.label,
    required this.value,
    this.bold = false,
  });

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4.h),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
