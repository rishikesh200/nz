import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import 'package:nyufaz/core/layout/app_layout.dart';
import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/core/theme/app_gradients.dart';
import 'package:nyufaz/core/widgets/common/app_gradient_button.dart';
import 'package:nyufaz/core/widgets/common/app_page_scaffold.dart';
import 'package:nyufaz/core/widgets/common/glass_surface.dart';
import 'package:nyufaz/features/orders/models/order_model.dart';
import 'package:nyufaz/features/face_analysis/services/skin_analysis_session_flow.dart';

/// Shown after a successful checkout. Displays a summary of the placed order.
class OrderConfirmationScreen extends ConsumerWidget {
  const OrderConfirmationScreen({super.key, required this.order});
  final OrderModel order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppPageScaffold(
      child: SingleChildScrollView(
        padding: AppLayout.insets(context, horizontal: 24, vertical: 24),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: AppLayout.contentMaxWidth(context),
            ),
            child: Column(
              children: [
                SizedBox(height: 16.h),
                // ── success icon ──────────────────────────────────────────
                Container(
                  width: 96.w,
                  height: 96.w,
                  decoration: BoxDecoration(
                    gradient: AppGradients.button,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: 52.sp,
                  ),
                ),
                SizedBox(height: 20.h),
                Text(
                  'Order Confirmed!',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 6.h),
                Text(
                  'Order #${order.id.substring(0, 8).toUpperCase()}',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textPrimary.withValues(alpha: 0.7),
                  ),
                ),
                SizedBox(height: 32.h),

                // ── customer info ────────────────────────────────────────
                if (order.customerName.isNotEmpty ||
                    order.customerGender.isNotEmpty)
                  GlassSection(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Customer',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        SizedBox(height: 10.h),
                        if (order.customerName.isNotEmpty)
                          _InfoRow(label: 'Name', value: order.customerName),
                        if (order.customerGender.isNotEmpty)
                          _InfoRow(
                            label: 'Gender',
                            value: order.customerGender,
                          ),
                        if (order.customerSkinType.isNotEmpty)
                          _InfoRow(
                            label: 'Skin Type',
                            value: order.customerSkinType,
                          ),
                        if (order.customerAge.isNotEmpty)
                          _InfoRow(label: 'Age', value: order.customerAge),
                        if (order.stylistId.isNotEmpty)
                          _InfoRow(label: 'Stylist ID', value: order.stylistId),
                      ],
                    ),
                  ),

                SizedBox(height: 16.h),

                // ── items ────────────────────────────────────────────────
                GlassSection(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Items',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      SizedBox(height: 10.h),
                      ...order.packageItems.map(
                        (e) => _ItemRow(
                          name: e.package.name,
                          qty: e.quantity,
                          total: e.lineTotal,
                          icon: Icons.spa_outlined,
                        ),
                      ),
                      ...order.treatmentItems.map(
                        (e) => _ItemRow(
                          name: e.treatment.name,
                          qty: e.quantity,
                          total: e.lineTotal,
                          icon: Icons.auto_fix_high_outlined,
                        ),
                      ),
                      ...order.productItems.map(
                        (e) => _ItemRow(
                          name: e.product.name,
                          qty: e.quantity,
                          total: e.lineTotal,
                          icon: Icons.inventory_2_outlined,
                        ),
                      ),
                    ],
                  ),
                ),

                SizedBox(height: 16.h),

                // ── totals ───────────────────────────────────────────────
                GlassSection(
                  child: Column(
                    children: [
                      _TotalRow(
                        label: 'Sub Total',
                        value: '₹${order.subTotal}',
                      ),
                      if (order.couponDiscount > 0)
                        _TotalRow(
                          label: 'Coupon',
                          value: '- ₹${order.couponDiscount}',
                        ),
                      if (order.tax > 0)
                        _TotalRow(label: 'Tax (10%)', value: '₹${order.tax}'),
                      Divider(color: Colors.white24, height: 20.h),
                      _TotalRow(
                        label: 'Total Paid',
                        value: '₹${order.totalPayable}',
                        bold: true,
                      ),
                    ],
                  ),
                ),

                SizedBox(height: 32.h),
                Align(
                  alignment: Alignment.center,
                  child: AppGradientButton(
                    label: 'Home',
                    onPressed: () {
                      clearSalonCustomerSession(ref);
                      context.go('/');
                    },
                    borderRadius: 10,
                    widthMode: AppGradientButtonWidth.full,
                    padding: EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                    fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
                  ),
                ),

                // // ── actions ──────────────────────────────────────────────
                // AppGradientButton(
                //   label: 'New Customer',
                //   onPressed: () => context.go('/customer-info'),
                //   minHeight: 52,
                //   widthMode: AppGradientButtonWidth.full,
                // ),
                // // SizedBox(height: 12.h),
                // GlassButton(
                //   text: 'View Orders',
                //   onTap: () => context.push('/orders'),
                // ),
                // AppGradientButton(
                //   label: '',
                // //   onPressed: () => context.go('/customer-info'),
                // //   minHeight: 52,
                // //   widthMode: AppGradientButtonWidth.full,
                // )
                // SizedBox(height: 80.h),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 3.h),
      child: Row(
        children: [
          SizedBox(
            width: 100.w,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: AppColors.textPrimary.withValues(alpha: 0.7),
              ),
            ),
          ),
          Expanded(
            child: Text(
              ' : $value',
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.name,
    required this.qty,
    required this.total,
    required this.icon,
  });
  final String name;
  final int qty;
  final int total;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 5.h),
      child: Row(
        children: [
          Icon(
            icon,
            color: AppColors.textPrimary.withValues(alpha: 0.7),
            size: 18.sp,
          ),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(
              name,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textPrimary),
            ),
          ),
          Text(
            '×$qty',
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: AppColors.textPrimary.withValues(alpha: 0.7),
            ),
          ),
          SizedBox(width: 12.w),
          Text(
            '₹$total',
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(color: AppColors.textPrimary),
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
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: bold ? FontWeight.bold : null,
            ),
          ),
          Text(
            value,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: bold ? FontWeight.bold : null,
            ),
          ),
        ],
      ),
    );
  }
}
