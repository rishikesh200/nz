import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'dart:async';

import 'package:nyufaz/core/providers/session_provider.dart';
import 'package:nyufaz/features/customer_info/providers/saloon_customer_api_provider.dart';
import 'package:nyufaz/features/face_analysis/services/skin_analysis_session_flow.dart';
import 'package:nyufaz/features/session_app_data/models/session_app_data_models.dart';

/// ViewModel state for Before Face Analysis screen (MVVM).
class BeforeFaceAnalysisState {
  const BeforeFaceAnalysisState({
    this.selectedTabIndex = 0,
    this.filteredCustomers = const [],
    this.selectedCustomer,
    this.isExistingLookupLoading = false,
    this.existingLookupError,
    this.isNewMobileExistsChecking = false,
    this.newMobileAlreadyExists,
    this.questionnaireErrors = const {},
    this.selectedGender = 'Male',
    this.selectedSkinType = 'Normal',
    this.nameError,
    this.phoneError,
    this.emailError,
    this.ageError,
    this.genderError,
    this.skinTypeError,
  });

  final int selectedTabIndex;
  final List<Map<String, String>> filteredCustomers;
  final Map<String, String>? selectedCustomer;
  final bool isExistingLookupLoading;
  final String? existingLookupError;
  final bool isNewMobileExistsChecking;
  final bool? newMobileAlreadyExists;
  final Map<String, String> questionnaireErrors; // label -> error
  final String selectedGender;
  final String selectedSkinType;
  final String? nameError;
  final String? phoneError;
  final String? emailError;
  final String? ageError;
  final String? genderError;
  final String? skinTypeError;

  BeforeFaceAnalysisState copyWith({
    int? selectedTabIndex,
    List<Map<String, String>>? filteredCustomers,
    Map<String, String>? selectedCustomer,
    bool clearSelectedCustomer = false,
    bool? isExistingLookupLoading,
    String? existingLookupError,
    bool clearExistingLookupError = false,
    bool? isNewMobileExistsChecking,
    bool? newMobileAlreadyExists,
    Map<String, String>? questionnaireErrors,
    String? selectedGender,
    String? selectedSkinType,
    String? nameError,
    String? phoneError,
    String? emailError,
    String? ageError,
    String? genderError,
    String? skinTypeError,
  }) {
    return BeforeFaceAnalysisState(
      selectedTabIndex: selectedTabIndex ?? this.selectedTabIndex,
      filteredCustomers: filteredCustomers ?? this.filteredCustomers,
      selectedCustomer: clearSelectedCustomer
          ? null
          : (selectedCustomer ?? this.selectedCustomer),
      isExistingLookupLoading:
          isExistingLookupLoading ?? this.isExistingLookupLoading,
      existingLookupError: clearExistingLookupError
          ? null
          : (existingLookupError ?? this.existingLookupError),
      isNewMobileExistsChecking:
          isNewMobileExistsChecking ?? this.isNewMobileExistsChecking,
      newMobileAlreadyExists:
          newMobileAlreadyExists ?? this.newMobileAlreadyExists,
      questionnaireErrors: questionnaireErrors ?? this.questionnaireErrors,
      selectedGender: selectedGender ?? this.selectedGender,
      selectedSkinType: selectedSkinType ?? this.selectedSkinType,
      nameError: nameError ?? this.nameError,
      phoneError: phoneError ?? this.phoneError,
      emailError: emailError ?? this.emailError,
      ageError: ageError ?? this.ageError,
      genderError: genderError ?? this.genderError,
      skinTypeError: skinTypeError ?? this.skinTypeError,
    );
  }
}

/// ViewModel for Before Face Analysis: tab, filter, selection, validation, session update.
class BeforeFaceAnalysisViewModel
    extends StateNotifier<BeforeFaceAnalysisState> {
  BeforeFaceAnalysisViewModel(this._ref)
    : super(const BeforeFaceAnalysisState());

  final Ref _ref;
  static const int phoneMinDigits = 10;
  static const int phoneMaxDigits = 10;
  static const Duration _mobileCheckDebounce = Duration(milliseconds: 450);
  Timer? _mobileCheckTimer;
  int _mobileCheckRequestSeq = 0;
  int _existingLookupRequestSeq = 0;

  static String normalizePhoneDigits(String value) {
    return value.replaceAll(RegExp(r'\D'), '');
  }

  void setTab(int index) {
    state = state.copyWith(
      selectedTabIndex: index,
      clearSelectedCustomer: index == 0,
      filteredCustomers: const [],
      phoneError: null,
      clearExistingLookupError: true,
      isExistingLookupLoading: false,
      isNewMobileExistsChecking: false,
      newMobileAlreadyExists: null,
    );
  }

  Future<void> lookupExistingCustomerByPhone(String phone) async {
    final q = normalizePhoneDigits(phone);
    final requestId = ++_existingLookupRequestSeq;
    if (q.length < phoneMinDigits || q.length > phoneMaxDigits) {
      state = state.copyWith(
        filteredCustomers: const [],
        clearSelectedCustomer: true,
        isExistingLookupLoading: false,
        clearExistingLookupError: true,
        phoneError: null,
      );
      return;
    }

    state = state.copyWith(
      isExistingLookupLoading: true,
      clearExistingLookupError: true,
      filteredCustomers: const [],
    );
    try {
      final client = _ref.read(saloonCustomerApiClientProvider);
      final res = await client.lookupByMobile(mobileNumber: q);
      if (requestId != _existingLookupRequestSeq ||
          state.selectedTabIndex != 1) {
        return;
      }
      if (!res.found) {
        state = state.copyWith(
          filteredCustomers: const [],
          clearSelectedCustomer: true,
          isExistingLookupLoading: false,
          existingLookupError: 'No customer found for this number',
          phoneError: null,
        );
        return;
      }

      final data = res.data;
      final customer = <String, String>{
        'name': (data['name'] ?? '').toString(),
        'phone': (data['mobile_number'] ?? data['phone'] ?? q).toString(),
        'email': (data['email'] ?? '').toString(),
        'age': (data['age'] ?? '').toString(),
        'gender': (data['gender'] ?? '').toString(),
        'skinType': (data['skin_type'] ?? data['skinType'] ?? '').toString(),
        'saloon_reference': (data['saloon_reference'] ?? '').toString(),
      };

      state = state.copyWith(
        filteredCustomers: [customer],
        isExistingLookupLoading: false,
        clearExistingLookupError: true,
        phoneError: null,
      );
    } catch (e) {
      if (requestId != _existingLookupRequestSeq ||
          state.selectedTabIndex != 1) {
        return;
      }
      state = state.copyWith(
        filteredCustomers: const [],
        clearSelectedCustomer: true,
        isExistingLookupLoading: false,
        existingLookupError: 'Lookup failed. Please try again.',
        phoneError: null,
      );
    }
  }

  void selectCustomer(Map<String, String> customer) {
    state = state.copyWith(
      selectedCustomer: customer,
      selectedGender: customer['gender'] ?? 'Male',
      selectedSkinType: customer['skinType'] ?? 'Normal',
      filteredCustomers: [],
      nameError: null,
      phoneError: null,
      emailError: null,
      ageError: null,
      genderError: null,
      skinTypeError: null,
      clearExistingLookupError: true,
    );
  }

  void clearSelectedCustomer() {
    state = state.copyWith(selectedCustomer: null);
  }

  void setGender(String gender) {
    state = state.copyWith(selectedGender: gender, genderError: null);
  }

  void setSkinType(String skinType) {
    state = state.copyWith(selectedSkinType: skinType, skinTypeError: null);
  }

  void clearNameError() {
    state = state.copyWith(nameError: null);
  }

  void clearPhoneError() {
    state = state.copyWith(phoneError: null);
  }

  void clearExistingLookupError() {
    state = state.copyWith(clearExistingLookupError: true);
  }

  Future<void> checkNewCustomerMobileExists(String phone) async {
    _mobileCheckTimer?.cancel();
    final p = normalizePhoneDigits(phone);
    if (p.length < phoneMinDigits || p.length > phoneMaxDigits) {
      state = state.copyWith(
        isNewMobileExistsChecking: false,
        newMobileAlreadyExists: null,
      );
      return;
    }

    state = state.copyWith(
      isNewMobileExistsChecking: true,
      newMobileAlreadyExists: null,
    );
    final requestId = ++_mobileCheckRequestSeq;
    _mobileCheckTimer = Timer(_mobileCheckDebounce, () async {
      try {
        final client = _ref.read(saloonCustomerApiClientProvider);
        final exists = await client.mobileExists(mobileNumber: p);
        if (requestId != _mobileCheckRequestSeq) return;
        state = state.copyWith(
          isNewMobileExistsChecking: false,
          newMobileAlreadyExists: exists,
        );
      } catch (_) {
        if (requestId != _mobileCheckRequestSeq) return;
        state = state.copyWith(
          isNewMobileExistsChecking: false,
          newMobileAlreadyExists: null,
        );
      }
    });
  }

  void clearEmailError() {
    state = state.copyWith(emailError: null);
  }

  void clearAgeError() {
    state = state.copyWith(ageError: null);
  }

  void clearQuestionError(String label) {
    final key = label.trim();
    if (key.isEmpty) return;
    if (!state.questionnaireErrors.containsKey(key)) return;
    final next = Map<String, String>.from(state.questionnaireErrors);
    next.remove(key);
    state = state.copyWith(questionnaireErrors: next);
  }

  static String _normLabel(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');

  /// Name / phone / email are always shown at the top in questionnaire layout; required
  /// markers and validation follow API `contact` questions when present.
  static bool pinnedNameRequired(List<SessionQuestionnaireQuestion> sorted) {
    final contactQs = sorted.where((q) => q.isContact).toList();
    if (contactQs.isEmpty || !contactQs.any((q) => q.contactShowsName)) {
      return true;
    }
    return contactQs.any((q) => q.contactShowsName && q.required);
  }

  static bool pinnedPhoneRequired(List<SessionQuestionnaireQuestion> sorted) {
    final contactQs = sorted.where((q) => q.isContact).toList();
    if (contactQs.isEmpty || !contactQs.any((q) => q.contactShowsPhone)) {
      return true;
    }
    return contactQs.any((q) => q.contactShowsPhone && q.required);
  }

  static bool pinnedEmailRequired(List<SessionQuestionnaireQuestion> sorted) {
    final contactQs = sorted.where((q) => q.isContact).toList();
    if (contactQs.isEmpty || !contactQs.any((q) => q.contactShowsEmail)) {
      return false;
    }
    return contactQs.any((q) => q.contactShowsEmail && q.required);
  }

  /// When questionnaire drives the form, validate all questions (contact / number / yes_no).
  bool validateQuestionnaireDrivenForm({
    required WidgetRef ref,
    required List<SessionQuestionnaireQuestion> questions,
    required String name,
    required String phone,
    required String email,
    required String ageText,
  }) {
    final session = ref.read(sessionProvider);
    final answers = session.dynamicAnswers;
    final phoneDigits = normalizePhoneDigits(phone);
    final emailRegex = RegExp(r'^[\w.+-]+@[\w-]+\.[a-zA-Z]{2,}$');
    final qErrors = <String, String>{};
    String? nameError;
    String? phoneError;
    String? emailError;
    String? genderError;
    String? skinTypeError;

    final sorted = SessionQuestionnaireQuestion.sortedVisible(questions);
    if (sorted.isEmpty) {
      state = state.copyWith(
        questionnaireErrors: qErrors,
        nameError: null,
        phoneError: null,
        emailError: null,
        ageError: null,
        genderError: null,
        skinTypeError: null,
      );
      return true;
    }

    final nameReq = pinnedNameRequired(sorted);
    final phoneReq = pinnedPhoneRequired(sorted);
    final emailReq = pinnedEmailRequired(sorted);
    if (nameReq && name.trim().isEmpty) {
      nameError = 'Required';
    }
    if (phoneReq) {
      if (phoneDigits.length < phoneMinDigits ||
          phoneDigits.length > phoneMaxDigits) {
        phoneError = 'Enter exactly 10 digits';
      }
    } else if (phoneDigits.isNotEmpty &&
        (phoneDigits.length < phoneMinDigits ||
            phoneDigits.length > phoneMaxDigits)) {
      phoneError = 'Enter exactly 10 digits';
    }
    if (emailReq) {
      if (email.trim().isEmpty) {
        emailError = 'Required';
      } else if (!emailRegex.hasMatch(email.trim())) {
        emailError = 'Enter a valid email address';
      }
    } else if (email.trim().isNotEmpty &&
        !emailRegex.hasMatch(email.trim())) {
      emailError = 'Enter a valid email address';
    }

    for (final q in sorted) {
      if (q.isContact) {
        continue;
      }

      if (q.isNumber) {
        if (!q.required) continue;
        final minAge = (q.numberMin != null)
            ? q.numberMin!.clamp(14, 75)
            : 14;
        final raw = _normLabel(q.label) == 'age'
            ? ageText.trim()
            : (answers[q.label] ?? '').trim();
        final age = int.tryParse(raw);
        if (raw.isEmpty) {
          qErrors[q.label] = 'Required';
        } else if (age == null) {
          qErrors[q.label] = 'Enter a valid number';
        } else if (age < minAge || age > 75) {
          qErrors[q.label] = 'Age must be between $minAge and 75';
        }
        continue;
      }

      if (q.isYesNo && q.required) {
        final n = _normLabel(q.label);
        if (n == 'gender' || n == 'genderid') {
          if (state.selectedGender.trim().isEmpty) {
            genderError = 'Required';
          }
        } else if (n == 'skintype' ||
            n == 'skintypeid' ||
            n == 'skintypes') {
          if (state.selectedSkinType.trim().isEmpty) {
            skinTypeError = 'Required';
          }
        } else {
          final v = (answers[q.label] ?? '').trim();
          if (v.isEmpty) {
            qErrors[q.label] = 'Required';
          }
        }
      }
    }

    state = state.copyWith(
      questionnaireErrors: qErrors,
      nameError: nameError,
      phoneError: phoneError,
      emailError: emailError,
      ageError: null,
      genderError: genderError,
      skinTypeError: skinTypeError,
    );

    return qErrors.isEmpty &&
        nameError == null &&
        phoneError == null &&
        emailError == null &&
        genderError == null &&
        skinTypeError == null;
  }

  /// Legacy: extra chip-only questions (non–built-in) with [SessionQuestionnaireQuestion.chipOptions].
  bool _legacyDynamicQuestionnaireValid(
    WidgetRef ref,
    List<SessionQuestionnaireQuestion> questions,
  ) {
    final session = ref.read(sessionProvider);
    final answers = session.dynamicAnswers;
    final nextErrors = <String, String>{};

    bool isBuiltIn(String label) {
      final n = _normLabel(label);
      return n == 'gender' || n == 'skintype' || n == 'skintypeid';
    }

    final renderable = questions
        .where(
          (q) =>
              q.keyValue.toLowerCase().trim() != 'no' &&
              q.chipOptions.isNotEmpty &&
              !isBuiltIn(q.label),
        )
        .toList();
    if (renderable.isEmpty) return true;

    for (final q in renderable) {
      if (!q.required) continue;
      final v = (answers[q.label] ?? '').trim();
      if (v.isEmpty) {
        nextErrors[q.label] = 'Required';
      }
    }

    state = state.copyWith(questionnaireErrors: nextErrors);
    return nextErrors.isEmpty;
  }

  static String resolveAgeForSession(
    List<SessionQuestionnaireQuestion> questions,
    String ageText,
    Map<String, String> dynamicAnswers,
  ) {
    final sorted = SessionQuestionnaireQuestion.sortedVisible(questions);
    final hasAge = sorted.any(
      (q) => q.isNumber && _normLabel(q.label) == 'age',
    );
    if (hasAge) return ageText.trim();
    SessionQuestionnaireQuestion? nq;
    for (final q in sorted) {
      if (q.isNumber) {
        nq = q;
        break;
      }
    }
    if (nq != null) return (dynamicAnswers[nq.label] ?? ageText).trim();
    return ageText.trim();
  }

  /// Validates form, updates session, and navigates to face-scan. Returns true if navigated.
  Future<bool> submit(
    WidgetRef ref,
    BuildContext context, {
    required String name,
    required String phone,
    required String email,
    required String ageText,
    List<SessionQuestionnaireQuestion> questionnaireQuestions = const [],
  }) async {
    final emailRegex = RegExp(r'^[\w.+-]+@[\w-]+\.[a-zA-Z]{2,}$');
    final phoneDigits = normalizePhoneDigits(phone);
    final age = int.tryParse(ageText.trim());

    final questionnaireDriven =
        SessionQuestionnaireQuestion.sortedVisible(questionnaireQuestions)
            .isNotEmpty;

    if (state.selectedTabIndex == 1) {
      if (state.selectedCustomer == null) {
        state = state.copyWith(phoneError: 'Select an existing customer');
        return false;
      }
      if (phoneDigits.length < phoneMinDigits ||
          phoneDigits.length > phoneMaxDigits) {
        state = state.copyWith(phoneError: 'Enter exactly 10 digits');
        return false;
      }
      if (questionnaireDriven) {
        if (!validateQuestionnaireDrivenForm(
          ref: ref,
          questions: questionnaireQuestions,
          name: name,
          phone: phone,
          email: email,
          ageText: ageText,
        )) {
          return false;
        }
      } else if (!_legacyDynamicQuestionnaireValid(ref, questionnaireQuestions)) {
        return false;
      }
      state = state.copyWith(phoneError: null);
      final prevRef = (state.selectedCustomer?['saloon_reference'] ?? '')
          .trim();
      final notifier = ref.read(sessionProvider.notifier);
      notifier.setPreviousSaloonReference(prevRef);
      // Force creating a fresh backend session for the existing customer flow
      // so the backend can migrate data from `previous_saloon_reference`.
      notifier.setSkinAnalysisSessionId('');
      final dynAnswers = ref.read(sessionProvider).dynamicAnswers;
      final ageForSession = resolveAgeForSession(
        questionnaireQuestions,
        ageText,
        dynAnswers,
      );
      ref
          .read(sessionProvider.notifier)
          .updateCustomerContact(name: name, phone: phoneDigits, email: email);
      ref
          .read(sessionProvider.notifier)
          .updateCustomerInfo(
            name: name,
            gender: state.selectedGender,
            skinType: state.selectedSkinType,
            age: ageForSession,
          );
      // Do not block UI transition on session creation.
      unawaited(ensurePersistedSkinAnalysisSession(ref));
      context.push('/face-scan');
      return true;
    }

    if (questionnaireDriven) {
      if (!validateQuestionnaireDrivenForm(
        ref: ref,
        questions: questionnaireQuestions,
        name: name,
        phone: phone,
        email: email,
        ageText: ageText,
      )) {
        return false;
      }
      String? effectivePhoneError = state.phoneError;
      if (effectivePhoneError == null &&
          state.newMobileAlreadyExists == true) {
        effectivePhoneError = 'Mobile number already exists';
        state = state.copyWith(phoneError: effectivePhoneError);
      }
      if (effectivePhoneError != null) {
        return false;
      }
    } else {
      final nameError = name.isEmpty ? 'Name is required' : null;
      final phoneError = phoneDigits.isEmpty
          ? 'Phone is required'
          : (phoneDigits.length < phoneMinDigits ||
                phoneDigits.length > phoneMaxDigits)
          ? 'Phone must be exactly 10 digits'
          : null;
      final emailError = email.isEmpty
          ? null
          : !emailRegex.hasMatch(email)
          ? 'Enter a valid email address'
          : null;
      final ageError = ageText.isEmpty
          ? 'Age is required'
          : (age == null
                ? 'Age must be a number'
                : (age < 14 || age > 75)
                ? 'Age must be between 14 and 75'
                : null);
      final genderError = state.selectedGender.trim().isEmpty
          ? 'Gender is required'
          : null;
      final skinTypeError = state.selectedSkinType.trim().isEmpty
          ? 'Skin type is required'
          : null;

      String? effectivePhoneError = phoneError;
      if (effectivePhoneError == null &&
          state.newMobileAlreadyExists == true) {
        effectivePhoneError = 'Mobile number already exists';
      }

      state = state.copyWith(
        nameError: nameError,
        phoneError: effectivePhoneError,
        emailError: emailError,
        ageError: ageError,
        genderError: genderError,
        skinTypeError: skinTypeError,
      );

      if (nameError != null ||
          effectivePhoneError != null ||
          emailError != null ||
          ageError != null ||
          genderError != null ||
          skinTypeError != null) {
        return false;
      }

      if (!_legacyDynamicQuestionnaireValid(ref, questionnaireQuestions)) {
        return false;
      }
    }

    final dynAnswers = ref.read(sessionProvider).dynamicAnswers;
    final ageForSession = resolveAgeForSession(
      questionnaireQuestions,
      ageText,
      dynAnswers,
    );

    ref
        .read(sessionProvider.notifier)
        .updateCustomerContact(name: name, phone: phoneDigits, email: email);
    ref
        .read(sessionProvider.notifier)
        .updateCustomerInfo(
          name: name,
          gender: state.selectedGender,
          skinType: state.selectedSkinType,
          age: ageForSession,
        );
    context.push('/face-scan');
    return true;
  }

  /// Initialize gender/skin type from session (call once when screen loads).
  void initializeFromSession(String gender, String skinType) {
    state = state.copyWith(
      selectedGender: gender.isNotEmpty ? gender : 'Male',
      selectedSkinType: skinType.isNotEmpty ? skinType : 'Normal',
    );
  }

  @override
  void dispose() {
    _mobileCheckTimer?.cancel();
    super.dispose();
  }
}

final beforeFaceAnalysisViewModelProvider =
    StateNotifierProvider<BeforeFaceAnalysisViewModel, BeforeFaceAnalysisState>(
      (ref) => BeforeFaceAnalysisViewModel(ref),
    );
