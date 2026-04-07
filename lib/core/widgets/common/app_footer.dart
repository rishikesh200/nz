import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nyufaz/core/layout/app_layout.dart';
import 'package:nyufaz/features/session_app_data/providers/session_app_data_providers.dart';

/// Shared footer for all pages. Uses org logo from app-data when available.
class AppFooter extends ConsumerWidget {
  const AppFooter({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logoUrl = ref.watch(pageSetupProvider).valueOrNull?.orgLogoUrl;
    final height = AppLayout.isLandscape(context) ? 24.h : 34.h;
    final width = AppLayout.isLandscape(context) ? 120.w : 150.w;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text('powered by', style: Theme.of(context).textTheme.bodySmall),
        SizedBox(width: 4.w),
        SizedBox(
          height: height,
          width: width,
          child: (logoUrl != null && logoUrl.isNotEmpty)
              ? Image.network(
                  logoUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => Image.asset(
                    'assets/images/logo.png',
                    fit: BoxFit.contain,
                  ),
                )
              : Image.asset('assets/images/logo.png', fit: BoxFit.contain),
        ),
      ],
    );
  }
}
