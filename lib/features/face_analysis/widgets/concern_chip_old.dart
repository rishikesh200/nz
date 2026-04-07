import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/features/face_analysis/config/skin_condition_config.dart';
import 'package:nyufaz/features/face_analysis/models/face_analysis_result.dart';

/// One concern item for display (display name, original key, score, color).
typedef ConcernItem = ({
  String name,
  String originalName,
  double score,
  Color color,
});

/// Builds the same concern list as the face analysis result screen (label scores, skin conditions, detections).
List<ConcernItem> buildConcernItems(FaceAnalysisResult result) {
  final byKey = <String, ConcernItem>{};
  void addItem({required String key, required double score}) {
    final k = key.trim();
    if (k.isEmpty) return;
    if (k == 'Unknown' || k == 'Mole') return;
    // Prefer earlier (usually skinLabelScores) if already present.
    byKey.putIfAbsent(
      k,
      () => (
        name: getConditionDisplayName(k),
        originalName: k,
        score: score.clamp(0.0, 100.0),
        color: getConditionColor(k),
      ),
    );
  }

  final labelScores = result.skinScore?.skinLabelScores;
  if (labelScores != null && labelScores.isNotEmpty) {
    for (final e in labelScores.entries) {
      addItem(key: e.key, score: e.value);
    }
  }
  if (result.skinConditions != null) {
    const keys = [
      'Hydration',
      'Oxygen',
      'Smoothness',
      'Dullness',
      'Uneven Skintone',
    ];
    const backKeys = [
      'hydration',
      'oxygen',
      'smoothness',
      'dullness',
      'uneven_skintone',
    ];
    for (var i = 0; i < keys.length; i++) {
      final c =
          result.skinConditions![backKeys[i]] ??
          result.skinConditions![keys[i]];
      if (c != null) {
        addItem(key: keys[i], score: c.score);
      }
    }
  }
  for (final d in result.detections) {
    final score = d.score ?? (d.confidence * 100);
    addItem(key: d.className, score: score);
  }
  final list = byKey.values.toList();
  list.sort((a, b) => a.score.compareTo(b.score));
  return list;
}

/// Same concern chip used on the face analysis result screen (dot + label + score %).
class ConcernChip extends StatelessWidget {
  const ConcernChip({
    super.key,
    required this.label,
    required this.score,
    required this.color,
    this.selected = false,
    this.onTap,
  });

  final String label;
  final double score;
  final Color color;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20.r),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.2) : Colors.white,
            borderRadius: BorderRadius.circular(20.r),
            border: Border.all(
              color: selected ? color : AppColors.borderColor,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              SizedBox(width: 8.w),
              Text(
                label,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: selected ? FontWeight.w600 : null,
                ),
              ),
              SizedBox(width: 6.w),
              Text(
                '${score.round()}%',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
