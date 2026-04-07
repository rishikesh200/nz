import 'package:flutter/material.dart';

import 'package:nyufaz/core/theme/app_colors.dart';

/// Centered loading indicator styled for NYUFAZ.
class AppLoading extends StatelessWidget {
  const AppLoading({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: CircularProgressIndicator(
        color: AppColors.primary,
        strokeWidth: 2.5,
      ),
    );
  }
}
