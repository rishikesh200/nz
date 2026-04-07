import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/features/session_app_data/providers/session_app_data_providers.dart';

/// App header: logo only. Back leading is shown by [AppPageScaffold] SliverAppBar.
class AppHeader extends ConsumerWidget {
  const AppHeader({super.key, this.showBackButton = true});

  /// No longer used here; back button is in scaffold. Kept for API compatibility.
  final bool showBackButton;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logoUrl = ref.watch(pageSetupProvider).valueOrNull?.orgLogoUrl;
    final logoHeight = 88.h;
    final logoWidth = 220.w;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 2.h),
        child: Center(
          child: Container(
            height: logoHeight,
            width: logoWidth,
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 1.h),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14.r),
            ),
            child: logoUrl != null && logoUrl.isNotEmpty
                ? Image.network(
                    logoUrl,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) => Image.asset(
                      'assets/images/logo.png',
                      fit: BoxFit.contain,
                      cacheHeight: 100,
                      cacheWidth: 220,
                      errorBuilder: (context, error, stackTrace) => Icon(
                        Icons.image_not_supported,
                        size: 40.sp,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  )
                : Image.asset(
                    'assets/images/logo.png',
                    fit: BoxFit.contain,
                    cacheHeight: 100,
                    cacheWidth: 220,
                    errorBuilder: (context, error, stackTrace) => Icon(
                      Icons.image_not_supported,
                      size: 40.sp,
                      color: AppColors.textPrimary,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
