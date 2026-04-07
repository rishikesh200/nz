import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/features/face_analysis/config/skin_condition_config.dart';

/// Severity bar for pipeline conditions (dark = poor, light = good). Matches React.
class SeverityBar extends StatelessWidget {
  const SeverityBar({
    super.key,
    required this.conditionName,
    required this.score,
  });

  final String conditionName;
  final double score;

  @override
  Widget build(BuildContext context) {
    final gradient = kSeverityGradient[conditionName];
    if (gradient == null) return const SizedBox.shrink();

    // React parity: keep the severity bar gradient + labels only (no "$condition: xx%").
    // Container is translucent so it stays readable on top of the image.
    final Widget labels = conditionName == 'Hydration'
        ? Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: const [Text('Severe'), Text('Average'), Text('Good')],
          )
        : Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                conditionName == 'Oxygen'
                    ? 'Poor'
                    : conditionName == 'Dullness'
                    ? 'Dull'
                    : conditionName == 'Smoothness'
                    ? 'Rough'
                    : conditionName == 'Uneven Skintone'
                    ? 'Uneven'
                    : 'Low',
              ),
              Text(
                conditionName == 'Oxygen'
                    ? 'Rich'
                    : conditionName == 'Dullness'
                    ? 'Radiant'
                    : conditionName == 'Smoothness'
                    ? 'Smooth'
                    : conditionName == 'Uneven Skintone'
                    ? 'Even'
                    : 'Good',
              ),
            ],
          );

    // Keep this overlay compact so it visually reads as "inside the image"
    // (React's `.severity-bar-gradient-only`).
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(8.r),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 10.h,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6.r),
              gradient: LinearGradient(
                colors: [gradient.dark, gradient.light],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
            ),
          ),
          SizedBox(height: 3.h),
          DefaultTextStyle.merge(
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
            child: labels,
          ),
        ],
      ),
    );
  }
}
