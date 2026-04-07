import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter/services.dart';
import 'dart:async';

import 'package:nyufaz/core/layout/app_layout.dart';
import 'package:nyufaz/core/providers/session_provider.dart';
import 'package:nyufaz/core/theme/app_colors.dart';
import 'package:nyufaz/core/theme/app_gradients.dart';
import 'package:nyufaz/core/widgets/common/app_gradient_button.dart';
import 'package:nyufaz/core/widgets/common/app_page_scaffold.dart';
import 'package:nyufaz/core/widgets/common/glass_skeleton.dart';
import 'package:nyufaz/core/widgets/common/glass_surface.dart';
import 'package:nyufaz/features/face_analysis/view/disclaimer_bottom_sheet.dart';
import 'package:nyufaz/features/face_analysis/view_models/before_face_analysis_view_model.dart';
import 'package:nyufaz/features/session_app_data/models/session_app_data_models.dart';
import 'package:nyufaz/features/session_app_data/providers/session_app_data_providers.dart';

/// Before face analysis — collect customer info (New or Existing).
/// Shown after stylist login / dashboard, then navigates to face-scan.
class BeforeFaceAnalysisScreen extends ConsumerStatefulWidget {
  const BeforeFaceAnalysisScreen({super.key});

  @override
  ConsumerState<BeforeFaceAnalysisScreen> createState() =>
      _BeforeFaceAnalysisScreenState();
}

class _BeforeFaceAnalysisScreenState
    extends ConsumerState<BeforeFaceAnalysisScreen> {
  final _ageController = TextEditingController();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final Map<String, TextEditingController> _numberFieldControllers = {};
  final Map<String, TextEditingController> _selectTextControllers = {};
  bool _startInProgress = false;

  @override
  void initState() {
    super.initState();
    final session = ref.read(sessionProvider);
    final savedAge = int.tryParse(session.customerAge.trim());
    final effectiveAge = savedAge == null ? 22 : savedAge.clamp(14, 75);
    _ageController.text = '$effectiveAge';
    _nameController.text = session.customerName;
    _phoneController.text = session.customerPhone;
    _emailController.text = session.customerEmail;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Warm up app-data and questionnaire in background; UI stays interactive.
      ref.read(sessionAppDataWarmupProvider);
      ref.read(questionnaireProvider);
      ref
          .read(beforeFaceAnalysisViewModelProvider.notifier)
          .initializeFromSession(
            session.customerGender,
            session.customerSkinType,
          );
    });
  }

  int _currentAgeOrDefault() {
    final raw = _ageController.text.trim();
    final parsed = int.tryParse(raw);
    if (parsed == null) return 22;
    if (parsed < 14) return 14;
    if (parsed > 75) return 75;
    return parsed;
  }

  void _setAge(int age) {
    if (!mounted) return;
    final v = age.clamp(14, 75);
    _ageController.text = v.toString();
    _ageController.selection = TextSelection.collapsed(
      offset: _ageController.text.length,
    );
    ref.read(beforeFaceAnalysisViewModelProvider.notifier).clearAgeError();
  }

  @override
  void dispose() {
    _ageController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    for (final c in _numberFieldControllers.values) {
      c.dispose();
    }
    _numberFieldControllers.clear();
    for (final c in _selectTextControllers.values) {
      c.dispose();
    }
    _selectTextControllers.clear();
    super.dispose();
  }

  Future<void> _onStartScan() async {
    if (_startInProgress) return;
    final token = ref.read(sessionProvider).appSessionToken.trim();
    final accepted = await showDisclaimerBottomSheet(
      context,
      appSessionToken: token,
    );
    if (!accepted) return;
    setState(() => _startInProgress = true);
    final vm = ref.read(beforeFaceAnalysisViewModelProvider.notifier);
    try {
      // Never block CTA navigation on questionnaire network latency.
      final questions =
          ref.read(questionnaireProvider).valueOrNull ??
          const <SessionQuestionnaireQuestion>[];
      // Keep warming questionnaire in background for later interactions.
      unawaited(ref.read(questionnaireProvider.future));
      await vm.submit(
        ref,
        context,
        name: _nameController.text.trim(),
        phone: _phoneController.text.trim(),
        email: _emailController.text.trim(),
        ageText: _ageController.text.trim(),
        questionnaireQuestions: questions,
      );
    } finally {
      if (mounted) setState(() => _startInProgress = false);
    }
  }

  Future<void> _onFindExistingCustomer() async {
    final vm = ref.read(beforeFaceAnalysisViewModelProvider.notifier);
    await vm.lookupExistingCustomerByPhone(_phoneController.text.trim());
  }

  void _switchToNewCustomer() {
    final vm = ref.read(beforeFaceAnalysisViewModelProvider.notifier);
    vm.setTab(0);
    _nameController.clear();
    _phoneController.clear();
    _emailController.clear();
    _ageController.text = '22';
  }

  String _normLabel(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');

  bool _isBuiltInFieldQuestion(SessionQuestionnaireQuestion q) {
    final n = _normLabel(q.label);
    return n == 'gender' || n == 'skintype' || n == 'skintypeid';
  }

  SessionQuestionnaireQuestion? _findQuestionByNormalizedLabel(
    List<SessionQuestionnaireQuestion> questions,
    String normalized,
  ) {
    for (final q in questions) {
      if (_normLabel(q.label) == normalized) return q;
    }
    return null;
  }

  void _syncExtraNumberControllers(
    List<SessionQuestionnaireQuestion> sorted,
    SessionState session,
  ) {
    final want = <String>{};
    for (final q in sorted) {
      if (!q.isNumber) continue;
      if (_normLabel(q.label) == 'age') continue;
      want.add(q.label);
      _numberFieldControllers.putIfAbsent(q.label, () {
        final t = session.dynamicAnswers[q.label] ?? '';
        return TextEditingController(text: t);
      });
    }
    for (final k in _numberFieldControllers.keys.toList()) {
      if (!want.contains(k)) {
        _numberFieldControllers.remove(k)?.dispose();
      }
    }
  }

  /// React: select-like types with no `options` use a plain text field.
  void _syncSelectTextControllers(
    List<SessionQuestionnaireQuestion> sorted,
    SessionState session,
  ) {
    final want = <String>{};
    for (final q in sorted) {
      if (q.isContact || q.isNumber) continue;
      if (!q.isYesNo || !q.isSelectLikeEmptyOptionsText) continue;
      if (q.chipOptions.any((e) => e.trim().isNotEmpty)) continue;
      final n = _normLabel(q.label);
      if (n == 'gender' ||
          n == 'genderid' ||
          n == 'skintype' ||
          n == 'skintypeid' ||
          n == 'skintypes') {
        continue;
      }
      want.add(q.label);
      _selectTextControllers.putIfAbsent(q.label, () {
        final t = session.dynamicAnswers[q.label] ?? '';
        return TextEditingController(text: t);
      });
    }
    for (final k in _selectTextControllers.keys.toList()) {
      if (!want.contains(k)) {
        _selectTextControllers.remove(k)?.dispose();
      }
    }
  }

  List<Widget> _buildQuestionnaireDrivenFields(
    BeforeFaceAnalysisState state,
    List<SessionQuestionnaireQuestion> sorted,
    SessionState session, {
    required bool isNewCustomerTab,
  }) {
    _syncExtraNumberControllers(sorted, session);
    _syncSelectTextControllers(sorted, session);
    final vm = ref.read(beforeFaceAnalysisViewModelProvider.notifier);
    final out = <Widget>[
      _buildPinnedContactFields(
        state,
        sorted,
        isNewCustomerTab: isNewCustomerTab,
      ),
    ];
    var first = false;
    void gap() {
      if (!first) out.add(SizedBox(height: 15));
      first = false;
    }

    for (final q in sorted) {
      if (q.isContact) {
        continue;
      }
      if (q.isNumber) {
        gap();
        if (_normLabel(q.label) == 'age') {
          out.add(_buildAgeSectionFromQuestion(state, q, vm));
        } else {
          final c = _numberFieldControllers[q.label];
          if (c != null) {
            out.add(_buildExtraNumberSection(state, q, c, vm));
          }
        }
        continue;
      }
      if (q.isYesNo) {
        final n = _normLabel(q.label);
        if (n == 'gender' || n == 'genderid') {
          gap();
          out.add(_buildGenderQuestionBlock(state, q, vm));
        } else if (n == 'skintype' ||
            n == 'skintypeid' ||
            n == 'skintypes') {
          gap();
          out.add(_buildSkinTypeQuestionBlock(state, q, vm));
        } else if (q.chipOptions.any((e) => e.trim().isNotEmpty)) {
          gap();
          out.add(_buildGenericYesNoQuestion(state, q, session, vm));
        } else if (q.isSelectLikeEmptyOptionsText) {
          final c = _selectTextControllers[q.label];
          if (c != null) {
            gap();
            out.add(_buildSelectLikeTextSection(state, q, c, vm));
          }
        }
      }
    }
    return out;
  }

  /// Always first in questionnaire layout: Name, Phone, Email. Required `*` follows API
  /// `contact` questions when present ([BeforeFaceAnalysisViewModel.pinned*Required]).
  Widget _buildPinnedContactFields(
    BeforeFaceAnalysisState state,
    List<SessionQuestionnaireQuestion> sorted, {
    required bool isNewCustomerTab,
  }) {
    final vm = ref.read(beforeFaceAnalysisViewModelProvider.notifier);
    final nameReq = BeforeFaceAnalysisViewModel.pinnedNameRequired(sorted);
    final phoneReq = BeforeFaceAnalysisViewModel.pinnedPhoneRequired(sorted);
    final emailReq = BeforeFaceAnalysisViewModel.pinnedEmailRequired(sorted);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _buildSection(
          title: 'Name',
          required: nameReq,
          errorText: state.nameError,
          child: SizedBox(
            width: 280,
            child: GlassInput(
              hint: 'Enter customer name',
              controller: _nameController,
              onChanged: (_) {
                if (state.nameError == null) return;
                vm.clearNameError();
              },
              fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
              radius: 12.r,
              contentPadding: EdgeInsets.symmetric(horizontal: 2, vertical: 3),
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            ),
          ),
        ),
        SizedBox(height: 15),
        _buildSection(
          title: 'Phone',
          required: phoneReq,
          errorText: state.phoneError,
          child: SizedBox(
            width: 280,
            child: GlassInput(
              hint: 'Enter 10-digit phone number',
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(10),
              ],
              onChanged: (v) {
                if (state.phoneError != null) vm.clearPhoneError();
                if (isNewCustomerTab) vm.checkNewCustomerMobileExists(v);
              },
              fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
              radius: 12.r,
              contentPadding: EdgeInsets.symmetric(horizontal: 2, vertical: 3),
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            ),
          ),
        ),
        if (_phoneController.text.trim().isNotEmpty &&
            !_isPhoneLengthValid(_phoneController.text.trim()))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Enter exactly 10 digits',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        if (isNewCustomerTab && state.isNewMobileExistsChecking)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Checking mobile number...',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
            ),
          ),
        if (isNewCustomerTab && state.newMobileAlreadyExists == true)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'This mobile already exists. Use Existing Customer or enter a different number.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        SizedBox(height: 15),
        _buildSection(
          title: 'Email',
          required: emailReq,
          errorText: state.emailError,
          child: SizedBox(
            width: 280,
            child: GlassInput(
              hint: 'Enter email',
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              onChanged: (_) {
                if (state.emailError == null) return;
                vm.clearEmailError();
              },
              fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
              radius: 12.r,
              contentPadding: EdgeInsets.symmetric(horizontal: 2, vertical: 3),
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAgeSectionFromQuestion(
    BeforeFaceAnalysisState state,
    SessionQuestionnaireQuestion q,
    BeforeFaceAnalysisViewModel vm,
  ) {
    return _buildSection(
      title: q.label.trim().isEmpty ? 'Age' : q.label,
      required: q.required,
      errorText: state.questionnaireErrors[q.label] ?? state.ageError,
      child: SizedBox(
        width: 280,
        child: Row(
          children: [
            SizedBox(
              width: 66,
              child: AppGradientButton(
                label: '−',
                onPressed: () => _setAge(_currentAgeOrDefault() - 1),
                minHeight: 40,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 1,
                ),
                fontSize: Theme.of(context).textTheme.titleMedium?.fontSize,
                borderRadius: 8,
                widthMode: AppGradientButtonWidth.full,
              ),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: GlassInput(
                hint: 'Enter age (14-75)',
                controller: _ageController,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(2),
                ],
                onChanged: (_) {
                  vm.clearQuestionError(q.label);
                  if (state.ageError != null) vm.clearAgeError();
                },
                fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
                radius: 12.r,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 2,
                  vertical: 3,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 8,
                ),
              ),
            ),
            SizedBox(width: 10.w),
            SizedBox(
              width: 66,
              child: AppGradientButton(
                label: '+',
                onPressed: () => _setAge(_currentAgeOrDefault() + 1),
                minHeight: 40,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 1,
                ),
                fontSize: Theme.of(context).textTheme.titleMedium?.fontSize,
                borderRadius: 8,
                widthMode: AppGradientButtonWidth.full,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExtraNumberSection(
    BeforeFaceAnalysisState state,
    SessionQuestionnaireQuestion q,
    TextEditingController controller,
    BeforeFaceAnalysisViewModel vm,
  ) {
    final minV = q.numberMin;
    final hint = minV != null ? 'Min $minV' : 'Enter number';
    return _buildSection(
      title: q.label,
      required: q.required,
      errorText: state.questionnaireErrors[q.label],
      child: SizedBox(
        width: 280,
        child: GlassInput(
          hint: hint,
          controller: controller,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (v) {
            ref
                .read(sessionProvider.notifier)
                .setDynamicAnswer(questionLabel: q.label, value: v);
            vm.clearQuestionError(q.label);
          },
          fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
          radius: 12.r,
          contentPadding: EdgeInsets.symmetric(horizontal: 2, vertical: 3),
          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        ),
      ),
    );
  }

  Widget _buildGenderQuestionBlock(
    BeforeFaceAnalysisState state,
    SessionQuestionnaireQuestion q,
    BeforeFaceAnalysisViewModel vm,
  ) {
    final opts = q.chipOptions.where((e) => e.trim().isNotEmpty).toList();
    final hasMaleFemale =
        opts.length == 2 &&
        opts.any((o) => o.toLowerCase().trim() == 'male') &&
        opts.any((o) => o.toLowerCase().trim() == 'female');

    Widget inner;
    if (opts.isEmpty || hasMaleFemale) {
      inner = Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 140,
            child: _GenderCard(
              label: 'Female',
              iconPath: 'assets/images/female_icon.png',
              selected: state.selectedGender == 'Female',
              onTap: () {
                vm.setGender('Female');
                ref
                    .read(sessionProvider.notifier)
                    .setDynamicAnswer(
                      questionLabel: q.label,
                      value: 'Female',
                    );
                vm.clearQuestionError(q.label);
              },
            ),
          ),
          SizedBox(width: 16),
          SizedBox(
            width: 140,
            child: _GenderCard(
              label: 'Male',
              iconPath: 'assets/images/male_icon.png',
              selected: state.selectedGender == 'Male',
              onTap: () {
                vm.setGender('Male');
                ref
                    .read(sessionProvider.notifier)
                    .setDynamicAnswer(
                      questionLabel: q.label,
                      value: 'Male',
                    );
                vm.clearQuestionError(q.label);
              },
            ),
          ),
        ],
      );
    } else {
      inner = Wrap(
        spacing: 10,
        runSpacing: 10,
        alignment: WrapAlignment.center,
        children: opts
            .map(
              (o) => SelectableGlassChip(
                label: o,
                selected: state.selectedGender == o,
                onTap: () {
                  vm.setGender(o);
                  ref
                      .read(sessionProvider.notifier)
                      .setDynamicAnswer(
                        questionLabel: q.label,
                        value: o,
                      );
                  vm.clearQuestionError(q.label);
                },
                minHeight: 44,
                chipPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                chipRadius: 10,
                fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
              ),
            )
            .toList(),
      );
    }

    return _buildSection(
      title: q.label.trim().isEmpty ? 'Gender' : q.label,
      required: q.required,
      errorText: state.genderError,
      child: inner,
    );
  }

  Widget _buildSkinTypeQuestionBlock(
    BeforeFaceAnalysisState state,
    SessionQuestionnaireQuestion q,
    BeforeFaceAnalysisViewModel vm,
  ) {
    final opts = q.chipOptions.where((e) => e.trim().isNotEmpty).toList();
    const defaultPairs = [
      ('Dry', 'assets/images/dry_icon.png'),
      ('Oily', 'assets/images/oily_icon.png'),
      ('Combination', 'assets/images/combination_icon.png'),
      ('Sensitive', 'assets/images/sensitive_icon.png'),
      ('Normal', 'assets/images/normal_icon.png'),
    ];

    String iconFor(String label) {
      final n = _normLabel(label);
      for (final p in defaultPairs) {
        if (_normLabel(p.$1) == n) return p.$2;
      }
      return 'assets/images/normal_icon.png';
    }

    final labels =
        opts.isEmpty ? defaultPairs.map((e) => e.$1).toList() : opts;

    return _buildSection(
      title: q.label.trim().isEmpty ? 'Skin Type' : q.label,
      required: q.required,
      errorText: state.skinTypeError,
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        alignment: WrapAlignment.center,
        children: labels
            .map(
              (label) => SizedBox(
                width: label.length >= 9 ? 130 : 120,
                child: _SkinTypeChip(
                  label: label,
                  iconPath: iconFor(label),
                  selected: state.selectedSkinType == label,
                  onTap: () {
                    vm.setSkinType(label);
                    ref
                        .read(sessionProvider.notifier)
                        .setDynamicAnswer(
                          questionLabel: q.label,
                          value: label,
                        );
                    vm.clearQuestionError(q.label);
                  },
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildSelectLikeTextSection(
    BeforeFaceAnalysisState state,
    SessionQuestionnaireQuestion q,
    TextEditingController controller,
    BeforeFaceAnalysisViewModel vm,
  ) {
    return _buildSection(
      title: q.label,
      required: q.required,
      errorText: state.questionnaireErrors[q.label],
      child: SizedBox(
        width: 280,
        child: GlassInput(
          hint: 'Enter ${q.label}',
          controller: controller,
          onChanged: (v) {
            ref
                .read(sessionProvider.notifier)
                .setDynamicAnswer(questionLabel: q.label, value: v);
            vm.clearQuestionError(q.label);
          },
          fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
          radius: 12.r,
          contentPadding: EdgeInsets.symmetric(horizontal: 2, vertical: 3),
          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        ),
      ),
    );
  }

  Widget _buildGenericYesNoQuestion(
    BeforeFaceAnalysisState state,
    SessionQuestionnaireQuestion q,
    SessionState session,
    BeforeFaceAnalysisViewModel vm,
  ) {
    final selected = (session.dynamicAnswers[q.label] ?? '').trim();
    final opts = q.chipOptions.where((e) => e.trim().isNotEmpty).toList();
    return _buildSection(
      title: q.label,
      required: q.required,
      errorText: state.questionnaireErrors[q.label],
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        alignment: WrapAlignment.center,
        children: opts
            .map(
              (opt) => SelectableGlassChip(
                label: opt,
                selected: selected == opt,
                onTap: () {
                  ref
                      .read(sessionProvider.notifier)
                      .setDynamicAnswer(
                        questionLabel: q.label,
                        value: opt,
                      );
                  vm.clearQuestionError(q.label);
                },
                minHeight: 44,
                chipPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                chipRadius: 10,
                fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
              ),
            )
            .toList(),
      ),
    );
  }

  List<Widget> _buildDynamicQuestionnaire(
    BeforeFaceAnalysisState state,
    List<SessionQuestionnaireQuestion> questions,
    SessionState session,
  ) {
    final vm = ref.read(beforeFaceAnalysisViewModelProvider.notifier);

    final renderable = questions
        .where(
          (q) =>
              q.keyValue != 'no' &&
              q.options.isNotEmpty &&
              !_isBuiltInFieldQuestion(q),
        )
        .toList();
    if (renderable.isEmpty) return const [];

    return [
      SizedBox(height: 18),
      ...renderable.map((q) {
        final selected = (session.dynamicAnswers[q.label] ?? '').trim();
        return Padding(
          padding: EdgeInsets.only(bottom: 15),
          child: _buildSection(
            title: q.label,
            required: q.required,
            errorText: state.questionnaireErrors[q.label],
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: q.options
                  .map(
                    (opt) => SelectableGlassChip(
                      label: opt,
                      selected: selected == opt,
                      onTap: () {
                        ref
                            .read(sessionProvider.notifier)
                            .setDynamicAnswer(
                              questionLabel: q.label,
                              value: opt,
                            );
                        vm.clearQuestionError(q.label);
                      },
                      minHeight: 44,
                      chipPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      chipRadius: 10,
                      fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
                    ),
                  )
                  .toList(),
            ),
          ),
        );
      }),
    ];
  }

  List<Widget> _buildQuestionnaireSkeleton() {
    return [
      SizedBox(height: 18.h),
      GlassSkeleton(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            SkeletonBox(height: 14, width: 180, radius: 8),
            SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                SkeletonBox(height: 44, width: 110, radius: 10),
                SkeletonBox(height: 44, width: 90, radius: 10),
                SkeletonBox(height: 44, width: 120, radius: 10),
              ],
            ),
            SizedBox(height: 16),
            SkeletonBox(height: 14, width: 160, radius: 8),
            SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                SkeletonBox(height: 44, width: 100, radius: 10),
                SkeletonBox(height: 44, width: 96, radius: 10),
                SkeletonBox(height: 44, width: 126, radius: 10),
              ],
            ),
          ],
        ),
      ),
    ];
  }

  Widget _buildTabBar(BeforeFaceAnalysisState state) {
    final vm = ref.read(beforeFaceAnalysisViewModelProvider.notifier);
    return Row(
      children: [
        Expanded(
          child: SelectableGlassChip(
            label: 'New Customer',
            selected: state.selectedTabIndex == 0,
            onTap: _switchToNewCustomer,
            minHeight: 44,
            chipPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            chipRadius: 8,
            fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
          ),
        ),
        SizedBox(width: 10.w),
        Expanded(
          child: SelectableGlassChip(
            label: 'Existing Customer',
            selected: state.selectedTabIndex == 1,
            onTap: () => vm.setTab(1),
            minHeight: 44,
            chipPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            chipRadius: 8,
            fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
          ),
        ),
      ],
    );
  }

  void _applySelectedCustomer(Map<String, String> customer) {
    ref
        .read(beforeFaceAnalysisViewModelProvider.notifier)
        .selectCustomer(customer);
    _nameController.text = customer['name'] ?? '';
    _phoneController.text = customer['phone'] ?? '';
    _emailController.text = customer['email'] ?? '';
    _ageController.text = customer['age'] ?? '22';
  }

  Widget _buildCustomerSuggestions(BeforeFaceAnalysisState state) {
    if (state.selectedCustomer != null) {
      final c = state.selectedCustomer!;
      return Padding(
        padding: EdgeInsets.only(top: 12.h),
        child: GlassSection(
          sigma: 16,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 12.h),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 20.r,
                  backgroundColor: AppColors.accent.withValues(alpha: 0.3),
                  child: Icon(
                    Icons.person,
                    color: AppColors.textPrimary,
                    size: 22.sp,
                  ),
                ),
                SizedBox(width: 12.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        c['name'] ?? '',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(height: 2.h),
                      Text(
                        c['phone'] ?? '',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => ref
                      .read(beforeFaceAnalysisViewModelProvider.notifier)
                      .clearSelectedCustomer(),
                  child: const Text('Change'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (state.filteredCustomers.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: 12.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Select a customer',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          SizedBox(height: 8.h),
          ...state.filteredCustomers.map(
            (c) => Padding(
              padding: EdgeInsets.only(bottom: 8.h),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => _applySelectedCustomer(c),
                  borderRadius: BorderRadius.circular(12.r),
                  child: GlassSection(
                    sigma: 16,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 12.w,
                        vertical: 12.h,
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 18.r,
                            backgroundColor: AppColors.accent.withValues(
                              alpha: 0.25,
                            ),
                            child: Icon(
                              Icons.person_outline,
                              color: AppColors.textPrimary,
                              size: 20.sp,
                            ),
                          ),
                          SizedBox(width: 12.w),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  c['name'] ?? '',
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        color: AppColors.textPrimary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                                SizedBox(height: 2.h),
                                Text(
                                  c['phone'] ?? '',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: AppColors.textSecondary,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.arrow_forward_ios,
                            size: 14.sp,
                            color: AppColors.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExistingCustomerUI(
    BeforeFaceAnalysisState state,
    SessionState session, {
    required List<SessionQuestionnaireQuestion> sorted,
    required bool useQuestionnaireLayout,
  }) {
    final vm = ref.read(beforeFaceAnalysisViewModelProvider.notifier);
    if (state.selectedCustomer != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _buildCustomerSuggestions(state),
          SizedBox(height: 20.h),
          if (useQuestionnaireLayout)
            ..._buildQuestionnaireDrivenFields(
              state,
              sorted,
              session,
              isNewCustomerTab: false,
            )
          else
            ..._buildCustomerFormFields(state),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _buildSection(
          title: 'Mobile number',
          required: true,
          errorText: state.phoneError,
          child: SizedBox(
            width: 360,
            child: Row(
              children: [
                Expanded(
                  child: GlassInput(
                    hint: 'Enter 10-digit mobile number',
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(10),
                    ],
                    onChanged: (_) {
                      vm.clearPhoneError();
                      vm.clearExistingLookupError();
                    },
                    fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
                    radius: 12.r,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 3,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                  ),
                ),
                SizedBox(width: 10.w),
                SizedBox(
                  width: 90.w,
                  child: AppGradientButton(
                    label: state.isExistingLookupLoading ? '...' : 'Find',
                    onPressed: state.isExistingLookupLoading
                        ? null
                        : _onFindExistingCustomer,
                    minHeight: 30,
                    widthMode: AppGradientButtonWidth.full,
                    borderRadius: 10,
                    fontSize: Theme.of(context).textTheme.bodyMedium?.fontSize,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (state.isExistingLookupLoading) ...[
          SizedBox(height: 8.h),
          Text(
            'Looking up customer...',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
        ],
        if (state.existingLookupError != null) ...[
          SizedBox(height: 8.h),
          _InlineError(state.existingLookupError!),
        ],
        _buildCustomerSuggestions(state),
      ],
    );
  }

  bool _isPhoneLengthValid(String value) {
    final digits = BeforeFaceAnalysisViewModel.normalizePhoneDigits(value);
    return digits.length >= BeforeFaceAnalysisViewModel.phoneMinDigits &&
        digits.length <= BeforeFaceAnalysisViewModel.phoneMaxDigits;
  }

  bool _canStartScan(BeforeFaceAnalysisState state) {
    if (_startInProgress) return false;
    if (state.isExistingLookupLoading || state.isNewMobileExistsChecking) {
      return false;
    }
    if (state.selectedTabIndex == 1 && state.selectedCustomer == null) {
      return false;
    }
    if (state.selectedTabIndex == 0 && state.newMobileAlreadyExists == true) {
      return false;
    }
    return true;
  }

  List<Widget> _buildCustomerFormFields(BeforeFaceAnalysisState state) {
    final vm = ref.read(beforeFaceAnalysisViewModelProvider.notifier);
    return [
      _buildSection(
        title: 'Name',
        required: true,
        errorText: state.nameError,
        child: SizedBox(
          width: 280,
          child: GlassInput(
            hint: 'Enter customer name',
            controller: _nameController,
            onChanged: (_) {
              if (state.nameError == null) return;
              vm.clearNameError();
            },
            fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
            radius: 12.r,
            contentPadding: EdgeInsets.symmetric(horizontal: 2, vertical: 3),
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          ),
        ),
      ),
      SizedBox(height: 15),
      _buildSection(
        title: 'Phone',
        required: true,
        errorText: state.phoneError,
        child: SizedBox(
          width: 280,
          child: GlassInput(
            hint: 'Enter 10-digit phone number',
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(10),
            ],
            onChanged: (v) {
              if (state.phoneError != null) vm.clearPhoneError();
              vm.checkNewCustomerMobileExists(v);
            },
            fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
            radius: 12.r,
            contentPadding: EdgeInsets.symmetric(horizontal: 2, vertical: 3),
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          ),
        ),
      ),
      if (_phoneController.text.trim().isNotEmpty &&
          !_isPhoneLengthValid(_phoneController.text.trim()))
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            'Enter exactly 10 digits',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.error,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      if (state.isNewMobileExistsChecking)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            'Checking mobile number...',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
        ),
      if (state.newMobileAlreadyExists == true)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            'This mobile already exists. Use Existing Customer or enter a different number.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.error,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      SizedBox(height: 15),
      _buildSection(
        title: 'Email',
        errorText: state.emailError,
        child: SizedBox(
          width: 280,
          child: GlassInput(
            hint: 'Enter email',
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            onChanged: (_) {
              if (state.emailError == null) return;
              vm.clearEmailError();
            },
            fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
            radius: 12.r,
            contentPadding: EdgeInsets.symmetric(horizontal: 2, vertical: 3),
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          ),
        ),
      ),
      SizedBox(height: 15),
      _buildSection(
        title: 'Age',
        required: true,
        errorText: state.ageError,
        child: SizedBox(
          width: 280,
          child: Row(
            children: [
              SizedBox(
                width: 66,
                child: AppGradientButton(
                  label: '−',
                  onPressed: () => _setAge(_currentAgeOrDefault() - 1),
                  minHeight: 40,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 1,
                  ),
                  fontSize: Theme.of(context).textTheme.titleMedium?.fontSize,
                  borderRadius: 8,
                  widthMode: AppGradientButtonWidth.full,
                ),
              ),
              SizedBox(width: 10.w),
              Expanded(
                child: GlassInput(
                  hint: 'Enter age (14-75)',
                  controller: _ageController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(2),
                  ],
                  onChanged: (_) {
                    if (state.ageError == null) return;
                    vm.clearAgeError();
                  },
                  fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
                  radius: 12.r,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 3,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                ),
              ),
              SizedBox(width: 10.w),
              SizedBox(
                width: 66,
                child: AppGradientButton(
                  label: '+',
                  onPressed: () => _setAge(_currentAgeOrDefault() + 1),
                  minHeight: 40,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 1,
                  ),
                  fontSize: Theme.of(context).textTheme.titleMedium?.fontSize,
                  borderRadius: 8,
                  widthMode: AppGradientButtonWidth.full,
                ),
              ),
            ],
          ),
        ),
      ),
      SizedBox(height: 15),
      _buildSection(
        title: 'Gender',
        required: true,
        errorText: state.genderError,
        child: Builder(
          builder: (context) {
            final questionnaire =
                ref.watch(questionnaireProvider).valueOrNull ??
                const <SessionQuestionnaireQuestion>[];
            final genderQ = _findQuestionByNormalizedLabel(
              questionnaire,
              'gender',
            );
            final opts = (genderQ?.options ?? const <String>[])
                .where((e) => e.trim().isNotEmpty)
                .toList();

            final hasMaleFemale =
                opts.length == 2 &&
                opts.any((o) => o.toLowerCase().trim() == 'male') &&
                opts.any((o) => o.toLowerCase().trim() == 'female');

            if (opts.isEmpty || hasMaleFemale) {
              // Keep existing UI when app-data doesn't specify, or is standard Male/Female.
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 140,
                    child: _GenderCard(
                      label: 'Female',
                      iconPath: 'assets/images/female_icon.png',
                      selected: state.selectedGender == 'Female',
                      onTap: () => vm.setGender('Female'),
                    ),
                  ),
                  SizedBox(width: 16),
                  SizedBox(
                    width: 140,
                    child: _GenderCard(
                      label: 'Male',
                      iconPath: 'assets/images/male_icon.png',
                      selected: state.selectedGender == 'Male',
                      onTap: () => vm.setGender('Male'),
                    ),
                  ),
                ],
              );
            }

            // App-data driven genders (no extra field; just options for same section).
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: opts
                  .map(
                    (o) => SelectableGlassChip(
                      label: o,
                      selected: state.selectedGender == o,
                      onTap: () => vm.setGender(o),
                      minHeight: 44,
                      chipPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      chipRadius: 10,
                      fontSize: Theme.of(context).textTheme.bodyLarge?.fontSize,
                    ),
                  )
                  .toList(),
            );
          },
        ),
      ),
      SizedBox(height: 15),
      _buildSection(
        title: 'Skin Type',
        required: true,
        errorText: state.skinTypeError,
        child: Builder(
          builder: (context) {
            final questionnaire =
                ref.watch(questionnaireProvider).valueOrNull ??
                const <SessionQuestionnaireQuestion>[];
            final skinTypeQ = _findQuestionByNormalizedLabel(
              questionnaire,
              'skintype',
            );
            final opts = (skinTypeQ?.options ?? const <String>[])
                .where((e) => e.trim().isNotEmpty)
                .toList();

            final defaultPairs = const [
              ('Dry', 'assets/images/dry_icon.png'),
              ('Oily', 'assets/images/oily_icon.png'),
              ('Combination', 'assets/images/combination_icon.png'),
              ('Sensitive', 'assets/images/sensitive_icon.png'),
              ('Normal', 'assets/images/normal_icon.png'),
            ];

            String iconFor(String label) {
              final n = _normLabel(label);
              for (final p in defaultPairs) {
                if (_normLabel(p.$1) == n) return p.$2;
              }
              // Unknown option from app-data: keep same chip style with a safe local icon.
              return 'assets/images/normal_icon.png';
            }

            final labels = opts.isEmpty
                ? defaultPairs.map((e) => e.$1).toList()
                : opts;

            return Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: labels
                  .map(
                    (label) => SizedBox(
                      width: label.length >= 9 ? 130 : 120,
                      child: _SkinTypeChip(
                        label: label,
                        iconPath: iconFor(label),
                        selected: state.selectedSkinType == label,
                        onTap: () => vm.setSkinType(label),
                      ),
                    ),
                  )
                  .toList(),
            );
          },
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(beforeFaceAnalysisViewModelProvider);
    final session = ref.watch(sessionProvider);
    final questionnaireAsync = ref.watch(questionnaireProvider);
    final questions =
        questionnaireAsync.value ?? const <SessionQuestionnaireQuestion>[];
    final sortedQuestions =
        SessionQuestionnaireQuestion.sortedVisible(questions);
    final useQuestionnaireLayout = sortedQuestions.isNotEmpty;
    return AppPageScaffold(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 8.h),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: AppLayout.contentMaxWidth(context),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 17),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    'Customer Info',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: 18),
                  _buildTabBar(state),
                  SizedBox(height: 20),
                  if (state.selectedTabIndex == 0) ...[
                    if (questionnaireAsync.isLoading && questions.isEmpty)
                      ..._buildQuestionnaireSkeleton()
                    else if (useQuestionnaireLayout)
                      ..._buildQuestionnaireDrivenFields(
                        state,
                        sortedQuestions,
                        session,
                        isNewCustomerTab: true,
                      )
                    else ...[
                      ..._buildCustomerFormFields(state),
                      ..._buildDynamicQuestionnaire(state, questions, session),
                    ],
                  ] else ...[
                    _buildExistingCustomerUI(
                      state,
                      session,
                      sorted: sortedQuestions,
                      useQuestionnaireLayout: useQuestionnaireLayout,
                    ),
                    if (state.selectedCustomer != null &&
                        !useQuestionnaireLayout) ...[
                      if (questionnaireAsync.isLoading && questions.isEmpty)
                        ..._buildQuestionnaireSkeleton()
                      else
                        ..._buildDynamicQuestionnaire(
                          state,
                          questions,
                          session,
                        ),
                    ],
                  ],

                  SizedBox(height: 48),

                  AppGradientButton(
                    label: 'Start Scan Now',
                    onPressed: _canStartScan(state) ? _onStartScan : null,
                    iconPath: 'assets/images/start_scanner_icon.png',
                    minHeight: 56,
                    animated: true,
                    borderRadius: 12.r,
                    padding: EdgeInsets.symmetric(horizontal: 48, vertical: 8),
                    fontSize: Theme.of(context).textTheme.labelLarge?.fontSize,
                    widthMode: AppGradientButtonWidth.fit,
                  ),
                  SizedBox(height: 100),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Only _buildSection changed: error now renders as _InlineError pill ──────
  Widget _buildSection({
    required String title,
    required Widget child,
    bool required = false,
    String? errorText,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel(title, required: required),
        // CHANGED: replaced plain bodySmall Text with a styled pill widget
        if (errorText != null) ...[
          SizedBox(height: 6.h),
          _InlineError(errorText),
        ],
        SizedBox(height: 12),
        child,
      ],
    );
  }

  Widget _sectionLabel(String text, {required bool required}) {
    final baseStyle = Theme.of(context).textTheme.labelLarge;
    if (!required) return Text(text, style: baseStyle);

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: text, style: baseStyle),
          TextSpan(
            text: ' *',
            style: baseStyle?.copyWith(
              color: Theme.of(context).colorScheme.error,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  _InlineError — replaces the old plain bodySmall Text error display
//  Pill shape: tinted background + border + icon + message
// ─────────────────────────────────────────────────────────────────────────────

class _InlineError extends StatelessWidget {
  const _InlineError(this.message);
  final String message;

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
      decoration: BoxDecoration(
        color: errorColor.withOpacity(0.10),
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(color: errorColor.withOpacity(0.35), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline_rounded, size: 13.sp, color: errorColor),
          SizedBox(width: 5.w),
          Text(
            message,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: errorColor,
              fontWeight: FontWeight.w600,
              fontSize: 12.sp,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  _GenderCard — unchanged from original
// ─────────────────────────────────────────────────────────────────────────────

class _GenderCard extends StatelessWidget {
  const _GenderCard({
    required this.label,
    required this.iconPath,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String iconPath;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const iconColor = AppColors.surface;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16.r),
        child: Container(
          padding: EdgeInsets.symmetric(vertical: 20, horizontal: 12),
          decoration: BoxDecoration(
            gradient: selected ? AppGradients.button : null,
            color: selected ? null : Colors.transparent,
            borderRadius: BorderRadius.circular(16.r),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 48,
                width: 48,
                child: Image.asset(
                  iconPath,
                  fit: BoxFit.contain,
                  color: iconColor,
                  cacheWidth: 48,
                  cacheHeight: 48,
                  errorBuilder: (_, __, ___) => Icon(
                    label == 'Female' ? Icons.female : Icons.male,
                    size: 40,
                    color: iconColor,
                  ),
                ),
              ),
              SizedBox(height: 8),
              Text(
                label,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: iconColor,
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

// ─────────────────────────────────────────────────────────────────────────────
//  _SkinTypeChip — unchanged from original
// ─────────────────────────────────────────────────────────────────────────────

class _SkinTypeChip extends StatelessWidget {
  const _SkinTypeChip({
    required this.label,
    required this.iconPath,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String iconPath;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    const iconColor = AppColors.surface;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12.r),
        child: Container(
          padding: isLandscape
              ? const EdgeInsets.symmetric(vertical: 12, horizontal: 14)
              : const EdgeInsets.symmetric(vertical: 19, horizontal: 12),
          decoration: BoxDecoration(
            gradient: selected ? AppGradients.button : null,
            color: selected ? null : Colors.transparent,
            borderRadius: BorderRadius.circular(12.r),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: 56,
                child: Image.asset(
                  iconPath,
                  fit: BoxFit.contain,
                  color: iconColor,
                  cacheWidth: 56,
                  cacheHeight: 56,
                  errorBuilder: (_, __, ___) =>
                      Icon(Icons.face, size: 24.sp, color: iconColor),
                ),
              ),
              SizedBox(height: 8.w),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: AppColors.surface,
                    fontWeight: selected ? FontWeight.w600 : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
