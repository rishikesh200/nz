import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import 'package:nyufaz/core/config/app_config.dart';
import 'package:nyufaz/core/services/local_storage_service.dart';

/// Holds all per-customer session data collected across the onboarding flow.
class SessionState {
  const SessionState({
    this.customerName = '',
    this.customerPhone = '',
    this.customerEmail = '',
    this.customerGender = '',
    this.customerSkinType = '',
    this.customerAge = '',
    this.dynamicAnswers = const {},
    this.skinGoals = const [],
    this.skinAnalysisSessionId = '',
    this.previousSaloonReference = '',
    this.appSessionToken = '',
  });

  final String customerName;
  final String customerPhone;
  final String customerEmail;
  final String customerGender;
  final String customerSkinType;
  final String customerAge;
  /// Dynamic questionnaire answers keyed by question label.
  final Map<String, String> dynamicAnswers;
  final List<String> skinGoals;
  /// Backend skin_reference from POST /api/session (React sessionManager). Used for detect-skin + stored descriptions.
  final String skinAnalysisSessionId;
  /// For "existing customer" flow: server-side reference used to migrate data into a new session.
  final String previousSaloonReference;
  /// Optional org-scoped app session token (e.g. from launch URL query).
  final String appSessionToken;

  SessionState copyWith({
    String? customerName,
    String? customerPhone,
    String? customerEmail,
    String? customerGender,
    String? customerSkinType,
    String? customerAge,
    Map<String, String>? dynamicAnswers,
    List<String>? skinGoals,
    String? skinAnalysisSessionId,
    String? previousSaloonReference,
    String? appSessionToken,
  }) => SessionState(
    customerName: customerName ?? this.customerName,
    customerPhone: customerPhone ?? this.customerPhone,
    customerEmail: customerEmail ?? this.customerEmail,
    customerGender: customerGender ?? this.customerGender,
    customerSkinType: customerSkinType ?? this.customerSkinType,
    customerAge: customerAge ?? this.customerAge,
    dynamicAnswers: dynamicAnswers ?? this.dynamicAnswers,
    skinGoals: skinGoals ?? this.skinGoals,
    skinAnalysisSessionId:
        skinAnalysisSessionId ?? this.skinAnalysisSessionId,
    previousSaloonReference: previousSaloonReference ?? this.previousSaloonReference,
    appSessionToken: appSessionToken ?? this.appSessionToken,
  );

  Map<String, dynamic> toJson() => {
    'customerName': customerName,
    'customerPhone': customerPhone,
    'customerEmail': customerEmail,
    'customerGender': customerGender,
    'customerSkinType': customerSkinType,
    'customerAge': customerAge,
    'dynamicAnswers': dynamicAnswers,
    'skinGoals': skinGoals,
    'skinAnalysisSessionId': skinAnalysisSessionId,
    'previousSaloonReference': previousSaloonReference,
    'appSessionToken': appSessionToken,
  };

  factory SessionState.fromJson(Map<String, dynamic> json) => SessionState(
    customerName: json['customerName'] as String? ?? '',
    customerPhone: json['customerPhone'] as String? ?? '',
    customerEmail: json['customerEmail'] as String? ?? '',
    customerGender: json['customerGender'] as String? ?? '',
    customerSkinType: json['customerSkinType'] as String? ?? '',
    customerAge: json['customerAge'] as String? ?? '',
    dynamicAnswers: json['dynamicAnswers'] is Map
        ? Map<String, String>.from(
            (json['dynamicAnswers'] as Map).map(
              (k, v) => MapEntry(k.toString(), v?.toString() ?? ''),
            ),
          )
        : const {},
    skinGoals: json['skinGoals'] != null
        ? List<String>.from(json['skinGoals'] as List)
        : [],
    skinAnalysisSessionId:
        json['skinAnalysisSessionId'] as String? ?? '',
    previousSaloonReference:
        json['previousSaloonReference'] as String? ?? '',
    appSessionToken: json['appSessionToken'] as String? ?? '',
  );
}

class SessionNotifier extends StateNotifier<SessionState> {
  SessionNotifier(this._storage) : super(const SessionState()) {
    _startFresh();
  }

  final LocalStorageService _storage;

  void _startFresh() {
    // Always start from welcome with a clean in-memory session.
    // We intentionally do not restore persisted stylist/customer flow state.
    state = const SessionState();

    // Best-effort cleanup of old persisted session blobs.
    _storage.clearSession();

    // Keep support for org token from launch URL / config.
    _hydrateAppSessionTokenFromLaunchUri();

    if (kDebugMode) {
      // Do not log token itself; only confirm whether it is set.
      final hasToken = state.appSessionToken.trim().isNotEmpty;
      debugPrint('[Session] Fresh start; appSessionToken set? $hasToken');
    }
  }

  void _persist() {
    // Session persistence is disabled by product requirement:
    // every app launch must start fresh from welcome.
  }

  void updateCustomerInfo({
    required String name,
    required String gender,
    required String skinType,
    required String age,
  }) {
    state = state.copyWith(
      customerName: name,
      customerGender: gender,
      customerSkinType: skinType,
      customerAge: age,
    );
    _persist();
  }

  void setDynamicAnswer({required String questionLabel, required String value}) {
    final key = questionLabel.trim();
    if (key.isEmpty) return;
    final next = Map<String, String>.from(state.dynamicAnswers);
    next[key] = value;
    state = state.copyWith(dynamicAnswers: next);
    _persist();
  }

  void clearDynamicAnswers() {
    if (state.dynamicAnswers.isEmpty) return;
    state = state.copyWith(dynamicAnswers: const {});
    _persist();
  }

  /// Updates contact details (after face analysis, before summary).
  void updateCustomerContact({
    required String name,
    required String phone,
    required String email,
  }) {
    state = state.copyWith(
      customerName: name,
      customerPhone: phone,
      customerEmail: email,
    );
    _persist();
  }

  void updateSkinGoals(List<String> goals) {
    state = state.copyWith(skinGoals: goals);
    _persist();
  }

  void setSkinAnalysisSessionId(String id) {
    state = state.copyWith(skinAnalysisSessionId: id.trim());
    _persist();
  }

  void setPreviousSaloonReference(String reference) {
    state = state.copyWith(previousSaloonReference: reference.trim());
    _persist();
  }

  void setAppSessionToken(String token) {
    state = state.copyWith(appSessionToken: token.trim());
    _persist();
  }

  /// Capture token from launch URL (`?app_session_token=...`) so API calls can
  /// remain org-scoped (required by previous-analysis endpoint).
  void _hydrateAppSessionTokenFromLaunchUri() {
    final current = state.appSessionToken.trim();
    if (current.isNotEmpty) return;
    final qp = Uri.base.queryParameters;

    final tokenFromQp = (qp['app_session_token'] ?? qp['appSessionToken'])
        ?.trim();
    final fallback = AppConfig.appSessionToken.trim();
    final token = (tokenFromQp ?? fallback).trim();
    if (token.isEmpty) return;

    if (kDebugMode) {
      debugPrint(
        '[Session] Hydrating appSessionToken from ${tokenFromQp != null && tokenFromQp.isNotEmpty ? "launch URL" : "AppConfig fallback"}',
      );
    }

    state = state.copyWith(appSessionToken: token);
  }

  /// Clears customer-specific data for the current flow.
  void clearCustomer() {
    state = state.copyWith(
      customerName: '',
      customerPhone: '',
      customerEmail: '',
      customerGender: '',
      customerSkinType: '',
      customerAge: '',
      dynamicAnswers: const {},
      skinGoals: [],
      skinAnalysisSessionId: '',
      previousSaloonReference: '',
    );
    _persist();
  }

  /// Full logout: clears the full in-memory session.
  void logout() {
    state = const SessionState();
    _persist();
    unawaited(_storage.clearPageSetupCache());
  }
}

final sessionProvider = StateNotifierProvider<SessionNotifier, SessionState>((
  ref,
) {
  final storage = ref.watch(localStorageServiceProvider);
  return SessionNotifier(storage);
});
