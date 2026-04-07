import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nyufaz/core/layout/app_layout.dart';
import 'package:nyufaz/core/config/app_config.dart';
import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/core/widgets/common/app_page_scaffold.dart';
import 'package:nyufaz/core/widgets/common/glass_surface.dart';
import 'package:nyufaz/features/treatments/models/treatment_model.dart';

/// Detail screen for a treatment; opened from the info icon on treatment cards.
class TreatmentDetailScreen extends StatelessWidget {
  const TreatmentDetailScreen({super.key, required this.treatment});

  final TreatmentModel treatment;

  Widget _fallback() => Container(
        width: 520.w,
        height: 300.w,
        color: Colors.grey.shade300,
        child: Icon(
          Icons.face_retouching_natural,
          color: Colors.grey,
          size: 48.sp,
        ),
      );

  Widget _heroImage() {
    final raw = treatment.imagePath.trim();
    final resolved = raw.startsWith('/')
        ? '${AppConfig.faceAnalysisBaseUrl.replaceAll(RegExp(r'/$'), '')}$raw'
        : raw;

    if (resolved.startsWith('http://') || resolved.startsWith('https://')) {
      return Image.network(
        resolved,
        width: 520.w,
        fit: BoxFit.cover,
        cacheWidth: 520,
        errorBuilder: (_, __, ___) => _fallback(),
      );
    }

    return Image.asset(
      treatment.imagePath,
      width: 520.w,
      fit: BoxFit.cover,
      cacheWidth: 520,
      errorBuilder: (_, __, ___) => _fallback(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final aboutText = treatment.aboutTreatmentPlainText ??
        treatment.descriptionPlainText ??
        treatment.majorUspPlainText;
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
                  treatment.name,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 8.h),
                if (treatment.hasDiscount)
                  Column(
                    children: [
                      Text(
                        '₹${treatment.unitNetPrice}',
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(
                              color: AppColors.textSecondary
                                  .withValues(alpha: 0.65),
                              fontWeight: FontWeight.bold,
                              decoration: TextDecoration.lineThrough,
                              decorationThickness: 2,
                            ),
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: 6.h),
                      Text(
                        '₹${treatment.unitSalePrice}',
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.bold,
                            ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  )
                else
                  Text(
                    '₹${treatment.unitNetPrice}',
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
                        children: treatment.treats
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
                        children: treatment.goals
                            .map((g) => GlassTagChip(label: g))
                            .toList(),
                      ),
                    ],
                  ),
                ),
                if (treatment.whyRecommendedNormalizedText != null) ...[
                  SizedBox(height: 16.h),
                  GlassSection(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Why recommended',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        SizedBox(height: 8.h),
                        Text(
                          treatment.whyRecommendedNormalizedText!,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: AppColors.textPrimary,
                                height: 1.4,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (treatment.majorUspPlainText != null) ...[
                  SizedBox(height: 16.h),
                  GlassSection(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Key benefit',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        SizedBox(height: 8.h),
                        Text(
                          treatment.majorUspPlainText!,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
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
                          'About treatment',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        SizedBox(height: 8.h),
                        Text(
                          aboutText,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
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
