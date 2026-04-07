import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nyufaz/core/layout/app_layout.dart';
import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/core/widgets/common/app_page_scaffold.dart';
import 'package:nyufaz/core/widgets/common/glass_surface.dart';
import 'package:nyufaz/features/treatments/models/package_model.dart';

/// Detail screen for a package; opened from the info icon on package cards.
class PackageDetailScreen extends StatelessWidget {
  const PackageDetailScreen({super.key, required this.package});

  final PackageModel package;

  @override
  Widget build(BuildContext context) {
    return AppPageScaffold(
      child: SingleChildScrollView(
        padding: AppLayout.pagePadding(context),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: AppLayout.contentMaxWidth(context)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (package.imagePath != null)
                  Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12.r),
                      child: Image.asset(
                        package.imagePath!,
                        width: 520.w,
                        // height: 120.w,
                        fit: BoxFit.cover,
                        cacheWidth: 520,
                        errorBuilder: (_, __, ___) => Container(
                          // width: 120.w,
                          // height: 120.w,
                          color: Colors.grey.shade300,
                          child: Icon(
                            Icons.spa,
                            color: Colors.grey,
                            size: 48.sp,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (package.imagePath != null) SizedBox(height: 16.h),
                Text(
                  package.name,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 8.h),
                Text(
                  '₹${package.price}',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                if (package.treatmentIds.isNotEmpty) ...[
                  SizedBox(height: 20.h),
                  GlassSection(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Includes treatments',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        SizedBox(height: 8.h),
                        Text(
                          package.treatmentIds.join(', '),
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: AppColors.textPrimary),
                        ),
                      ],
                    ),
                  ),
                ],
                if (package.description != null &&
                    package.description!.isNotEmpty) ...[
                  SizedBox(height: 16.h),
                  GlassSection(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Description',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        SizedBox(height: 8.h),
                        Text(
                          package.description!,
                          style: Theme.of(context).textTheme.bodyMedium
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
