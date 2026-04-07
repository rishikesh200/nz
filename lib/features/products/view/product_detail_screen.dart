import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nyufaz/core/layout/app_layout.dart';
import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/core/config/app_config.dart';
import 'package:nyufaz/core/widgets/common/app_page_scaffold.dart';
import 'package:nyufaz/core/widgets/common/glass_surface.dart';
import 'package:nyufaz/features/products/models/product_model.dart';

/// Detail screen for a product; opened from the info icon on product cards.
class ProductDetailScreen extends StatelessWidget {
  const ProductDetailScreen({super.key, required this.product});

  final ProductModel product;

  Widget _heroImage() {
    final raw = (product.imageUrl ?? '').trim();
    final resolvedFromUrl = raw.isNotEmpty
        ? (raw.startsWith('/')
            ? '${AppConfig.faceAnalysisBaseUrl.replaceAll(RegExp(r'/$'), '')}$raw'
            : raw)
        : '';

    if (resolvedFromUrl.startsWith('http://') ||
        resolvedFromUrl.startsWith('https://')) {
      return Image.network(
        resolvedFromUrl,
        width: 120.w,
        height: 120.w,
        fit: BoxFit.cover,
        cacheWidth: 120,
        cacheHeight: 120,
        errorBuilder: (_, __, ___) => _fallback(),
      );
    }

    return Image.asset(
      product.imagePath,
      width: 120.w,
      height: 120.w,
      fit: BoxFit.cover,
      cacheWidth: 120,
      cacheHeight: 120,
      errorBuilder: (_, __, ___) => _fallback(),
    );
  }

  Widget _fallback() => Container(
        width: 120.w,
        height: 120.w,
        color: Colors.grey.shade300,
        child: Icon(Icons.image, color: Colors.grey, size: 48.sp),
      );

  @override
  Widget build(BuildContext context) {
    final aboutText = product.descriptionPlainText ?? product.majorUspPlainText;
    return AppPageScaffold(
      child: SingleChildScrollView(
        padding: AppLayout.pagePadding(context),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: AppLayout.contentMaxWidth(context)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12.r),
                    child: _heroImage(),
                  ),
                ),
                SizedBox(height: 16.h),
                Text(
                  product.name,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.bold,
                      ),
                  textAlign: TextAlign.center,
                ),
                if (product.subtitle.isNotEmpty) ...[
                  SizedBox(height: 4.h),
                  Text(
                    product.subtitle,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                    textAlign: TextAlign.center,
                  ),
                ],
                SizedBox(height: 8.h),
                if (product.hasDiscount)
                  Column(
                    children: [
                      Text(
                        '₹${product.unitNetPrice}',
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(
                              color: AppColors.textSecondary.withValues(alpha: 0.65),
                              fontWeight: FontWeight.bold,
                              decoration: TextDecoration.lineThrough,
                              decorationThickness: 2,
                            ),
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: 6.h),
                      Text(
                        '₹${product.unitSalePrice}',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.bold,
                            ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  )
                else
                  Text(
                    '₹${product.unitNetPrice}',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.bold,
                        ),
                    textAlign: TextAlign.center,
                  ),
                SizedBox(height: 20.h),
                GlassSection(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Treats',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      SizedBox(height: 6.h),
                      Wrap(
                        spacing: 8.w,
                        runSpacing: 6.h,
                        children: product.treats
                            .map((t) => GlassTagChip(label: t))
                            .toList(),
                      ),
                      SizedBox(height: 12.h),
                      Text(
                        'Goals',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      SizedBox(height: 6.h),
                      Wrap(
                        spacing: 8.w,
                        runSpacing: 6.h,
                        children: product.goals
                            .map((g) => GlassTagChip(label: g))
                            .toList(),
                      ),
                    ],
                  ),
                ),
                if (product.whyRecommendedNormalizedText != null) ...[
                  SizedBox(height: 16.h),
                  GlassSection(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Why recommended',
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        SizedBox(height: 8.h),
                        Text(
                          product.whyRecommendedNormalizedText!,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(
                                color: AppColors.textPrimary,
                                height: 1.4,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (product.majorUspPlainText != null) ...[
                  SizedBox(height: 16.h),
                  GlassSection(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Key benefit',
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        SizedBox(height: 8.h),
                        Text(
                          product.majorUspPlainText!,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(
                                color: AppColors.textPrimary,
                                height: 1.4,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (aboutText != null && aboutText.isNotEmpty) ...[
                  SizedBox(height: 16.h),
                  GlassSection(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'About treatment/product',
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        SizedBox(height: 8.h),
                        Text(
                          aboutText,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(
                                color: AppColors.textPrimary,
                                height: 1.4,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
                SizedBox(height: 80.h),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
