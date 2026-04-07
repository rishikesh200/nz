import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/core/layout/app_layout.dart';
import 'package:nyufaz/core/widgets/common/app_page_scaffold.dart';
import 'package:nyufaz/core/widgets/common/glass_surface.dart';
import 'package:nyufaz/features/orders/models/order_model.dart';
import 'package:nyufaz/features/orders/providers/orders_provider.dart';

/// Shows the full history of placed orders stored locally.
class MyOrdersScreen extends ConsumerWidget {
  const MyOrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(ordersProvider);

    return AppPageScaffold(
      child: SingleChildScrollView(
        padding: AppLayout.pagePadding(context),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: AppLayout.contentMaxWidth(context)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Orders',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.bold,
                      ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 24.h),
                if (orders.isEmpty)
                  Center(
                    child: Padding(
                      padding: EdgeInsets.only(top: 80.h),
                      child: Column(
                        children: [
                          Icon(
                            Icons.receipt_long_outlined,
                            size: 64.sp,
                            color: Colors.white54,
                          ),
                          SizedBox(height: 16.h),
                          Text(
                            'No orders yet',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(color: Colors.white54),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ...orders.map((order) => _OrderCard(order: order)),
                SizedBox(height: 80.h),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order});
  final OrderModel order;

  String _formatDate(DateTime dt) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final min = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour < 12 ? 'AM' : 'PM';
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}, $h:$min $ampm';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: 16.h),
      child: GlassSection(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Order #${order.id.substring(0, 8).toUpperCase()}',
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                      ),
                      SizedBox(height: 2.h),
                      Text(
                        _formatDate(order.createdAt),
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: Colors.white60),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      EdgeInsets.symmetric(horizontal: 12.w, vertical: 4.h),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(20.r),
                    border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    '₹${order.totalPayable}',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 12.h),
            Divider(color: Colors.white12, height: 1),
            SizedBox(height: 10.h),

            // customer info row
            if (order.customerName.isNotEmpty || order.customerGender.isNotEmpty)
              _MetaRow(
                icon: Icons.person_outline,
                text: [
                  if (order.customerName.isNotEmpty) order.customerName,
                  if (order.customerGender.isNotEmpty) order.customerGender,
                  if (order.customerSkinType.isNotEmpty) order.customerSkinType,
                  if (order.customerAge.isNotEmpty) 'Age ${order.customerAge}',
                ].join(' · '),
              ),

            if (order.stylistId.isNotEmpty)
              _MetaRow(
                icon: Icons.badge_outlined,
                text: 'Stylist: ${order.stylistId}',
              ),

            _MetaRow(
              icon: Icons.shopping_bag_outlined,
              text:
                  '${order.totalItems} item${order.totalItems == 1 ? '' : 's'} '
                  '(${_itemsSummary(order)})',
            ),

            SizedBox(height: 10.h),
            Wrap(
              spacing: 6.w,
              runSpacing: 6.h,
              children: [
                if (order.couponDiscount > 0)
                  _Chip('Coupon -₹${order.couponDiscount}'),
                _Chip('Tax ₹${order.tax}'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _itemsSummary(OrderModel order) {
    final parts = <String>[];
    if (order.productItems.isNotEmpty) {
      parts.add('${order.productItems.length} products');
    }
    if (order.treatmentItems.isNotEmpty) {
      parts.add('${order.treatmentItems.length} treatments');
    }
    if (order.packageItems.isNotEmpty) {
      parts.add('${order.packageItems.length} packages');
    }
    return parts.join(', ');
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: 5.h),
      child: Row(
        children: [
          Icon(icon, size: 16.sp, color: Colors.white60),
          SizedBox(width: 6.w),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: Colors.white70),
            ),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 3.h),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: Colors.white24),
      ),
      child: Text(
        label,
        style: Theme.of(context)
            .textTheme
            .bodySmall
            ?.copyWith(color: Colors.white70),
      ),
    );
  }
}
