import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import 'package:nyufaz/core/layout/app_layout.dart';
import 'package:nyufaz/core/providers/session_provider.dart';
import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/core/widgets/common/app_gradient_button.dart';
import 'package:nyufaz/core/widgets/common/app_page_scaffold.dart';
import 'package:nyufaz/core/widgets/common/glass_surface.dart';
import 'package:nyufaz/features/session_app_data/providers/session_app_data_providers.dart';

/// Skin Goals — "What Is Your Primary Skin Goal? (Select Up To Two)",
/// glass container with selectable chips, then Next.
class SkinGoalsScreen extends ConsumerStatefulWidget {
  const SkinGoalsScreen({super.key});

  @override
  ConsumerState<SkinGoalsScreen> createState() => _SkinGoalsScreenState();
}

class _SkinGoalsScreenState extends ConsumerState<SkinGoalsScreen> {
  static const int maxSelections = 2;
  late List<String> _selected;
  String? _selectionError;
  bool _goalOptionsLoading = true;
  bool _didAutoSkip = false;
  List<String> _goalOptions = const [];
  /// From app-data `skin-goal`: `skin_goal_image` or `image` (saloon React parity).
  String _heroImageUrl = '';

  static const List<String> _goals = [
    'Reduce Breakouts',
    'Minimize Pores',
    'Minimize Redness',
    'Brighten Skin',
    'Reduce Dark Spots',
    'Improve Hydration',
    'Smooth Texture',
    'Reduce Dullness',
    'Reduce Fine Lines & Wrinkles',
    'Reduce Dark Circles',
    'Improve Firmness',
    'Even Skin Tone',
  ];

  @override
  void initState() {
    super.initState();
    _selected = List<String>.from(ref.read(sessionProvider).skinGoals);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadGoalOptions();
    });
  }

  Future<void> _loadGoalOptions() async {
    setState(() => _goalOptionsLoading = true);
    final token = ref.read(sessionProvider).appSessionToken.trim();
    if (token.isEmpty) {
      if (!mounted) return;
      setState(() {
        _goalOptions = List<String>.from(_goals);
        _heroImageUrl = '';
        _goalOptionsLoading = false;
      });
      _syncSelectionWithOptions();
      return;
    }

    try {
      final cfg = await ref.read(skinGoalConfigProvider.future);
      final selectedFields = cfg?.selectedFields ?? const <String>[];
      final heroUrl = (cfg?.imageUrl ?? '').trim();
      if (!mounted) return;

      if (selectedFields.isEmpty) {
        ref.read(sessionProvider.notifier).updateSkinGoals(const []);
        setState(() {
          _goalOptions = const [];
          _heroImageUrl = '';
          _goalOptionsLoading = false;
        });
        if (!_didAutoSkip) {
          _didAutoSkip = true;
          if (context.mounted) context.go('/summary');
        }
        return;
      }

      setState(() {
        _goalOptions = selectedFields;
        _heroImageUrl = heroUrl;
        _goalOptionsLoading = false;
      });
      _syncSelectionWithOptions();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _goalOptions = List<String>.from(_goals);
        _heroImageUrl = '';
        _goalOptionsLoading = false;
      });
      _syncSelectionWithOptions();
    }
  }

  void _syncSelectionWithOptions() {
    final allowed = _goalOptions.toSet();
    final filtered = _selected.where(allowed.contains).toList();
    if (filtered.length != _selected.length) {
      setState(() {
        _selected = filtered;
      });
    }
  }

  void _toggle(String goal) {
    setState(() {
      if (_selected.contains(goal)) {
        _selected.remove(goal);
      } else if (_selected.length < maxSelections) {
        _selected.add(goal);
      }

      if (_selected.isNotEmpty) _selectionError = null;
    });
  }

  void _onNext() {
    if (_goalOptionsLoading) return;
    if (_selected.isEmpty) {
      setState(() => _selectionError = 'Please select at least one skin goal');
      return;
    }
    ref.read(sessionProvider.notifier).updateSkinGoals(List.from(_selected));
    context.push('/summary');
  }

  @override
  Widget build(BuildContext context) {
    return AppPageScaffold(
      child: Padding(
        padding: AppLayout.insets(context, vertical: 5),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: AppLayout.contentMaxWidth(context),
            ),
            child: Padding(
              padding: AppLayout.insets(context, horizontal: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Align(
                  //   alignment: Alignment.topRight,
                  //   child: AppGradientButton(
                  //     label: 'Home',
                  //     onPressed: () => context.go('/'),
                  //     borderRadius: 10,
                  //     padding: EdgeInsets.symmetric(
                  //       horizontal: 14,
                  //       vertical: 5,
                  //     ),
                  //     fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
                  //   ),
                  // ),
                  // SizedBox(height: 16),
                  Text(
                    'Skin Goals',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: 18.h),
                  Text(
                    'Answer a few questions for better ${AppLayout.isLandscape(context) ? '' : '\n'} product recommendation',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: AppColors.textSecondary.withValues(alpha: 0.95),
                    ),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: 44.h),
                  _ProductImage(imageUrl: _heroImageUrl),
                  SizedBox(height: 44.h),
                  GlassSection(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Text(
                          'What Is Your Primary Skin Goal? (Select Up To Two)',
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                              ),
                        ),
                        SizedBox(height: 16.h),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_goalOptionsLoading)
                              Padding(
                                padding: EdgeInsets.symmetric(vertical: 24.h),
                                child: Center(
                                  child: SizedBox(
                                    width: 24.w,
                                    height: 24.w,
                                    child: const CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              )
                            else ...[
                              for (int i = 0; i < _goalOptions.length; i += 4) ...[
                                if (i > 0) SizedBox(height: 15.h),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (int j = 0; j < 4; j++) ...[
                                      if (j > 0) SizedBox(width: 10.w),
                                      Expanded(
                                        child: Builder(
                                          builder: (_) {
                                            final idx = i + j;
                                            if (idx >= _goalOptions.length) {
                                              return const SizedBox.shrink();
                                            }
                                            final goal = _goalOptions[idx];
                                            return RepaintBoundary(
                                              child: SelectableGlassChip(
                                                label: goal,
                                                selected: _selected.contains(goal),
                                                fontSize: Theme.of(
                                                  context,
                                                ).textTheme.bodyMedium?.fontSize,
                                                onTap: () => _toggle(goal),
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (_selectionError != null) ...[
                    SizedBox(height: 10.h),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _selectionError!,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.error,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                  SizedBox(height: 24),
                  AppGradientButton(
                    label: 'Next →',
                    onPressed: _goalOptionsLoading ? null : _onNext,
                    minHeight: 56,
                    borderRadius: 12.r,
                    padding: EdgeInsets.symmetric(horizontal: 68, vertical: 8),
                    fontSize: Theme.of(context).textTheme.labelLarge?.fontSize,
                    widthMode: AppGradientButtonWidth.fit,
                  ),
                  SizedBox(height: 100.h),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProductImage extends StatelessWidget {
  const _ProductImage({required this.imageUrl});

  final String imageUrl;

  @override
  Widget build(BuildContext context) {
    final url = imageUrl.trim();
    final child = url.isNotEmpty
        ? Image.network(
            url,
            height: 340,
            fit: BoxFit.contain,
            loadingBuilder: (context, child, progress) {
              if (progress == null) return child;
              return SizedBox(
                height: 340,
                child: Center(
                  child: SizedBox(
                    width: 36,
                    height: 36,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              );
            },
            errorBuilder: (_, __, ___) => _fallbackAsset(context),
          )
        : _fallbackAsset(context);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 24),
      child: child,
    );
  }

  Widget _fallbackAsset(BuildContext context) {
    return Image.asset(
      'assets/images/skin_goal.png',
      height: 340,
      fit: BoxFit.contain,
      cacheHeight: 340,
      errorBuilder: (_, __, ___) =>
          Icon(Icons.auto_awesome, size: 48.sp, color: Colors.white),
    );
  }
}
