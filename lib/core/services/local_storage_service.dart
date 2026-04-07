import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Provider that must be overridden in main() after SharedPreferences.getInstance().
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (_) => throw UnimplementedError('sharedPreferencesProvider not overridden'),
);

/// Thin typed wrapper over SharedPreferences for the app's local storage keys.
class LocalStorageService {
  LocalStorageService(this._prefs);
  final SharedPreferences _prefs;

  // ── keys ─────────────────────────────────────────────────────────────────
  static const _kSession = 'session_v1';
  static const _kSkinDetectionSessionId = 'skin_detection_session_id';
  static const _kCart = 'cart_v1';
  static const _kOrders = 'orders_v1';
  static const _kCustomers = 'customers_v1';
  static const _kStylistDashboard = 'stylist_dashboard_v1';
  static const _kPageSetupActiveToken = 'session_app_page_setup_token_v1';
  static const _kPageSetupPayload = 'session_app_page_setup_payload_v1';

  // ── session ───────────────────────────────────────────────────────────────
  Map<String, dynamic>? readSession() {
    final raw = _prefs.getString(_kSession);
    if (raw == null) return null;
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<void> writeSession(Map<String, dynamic> data) =>
      _prefs.setString(_kSession, jsonEncode(data));

  Future<void> clearSession() => _prefs.remove(_kSession);

  // ── backend skin session (POST/GET /api/session) ───────────────────────────
  String? getSkinDetectionSessionId() => _prefs.getString(_kSkinDetectionSessionId);

  Future<void> setSkinDetectionSessionId(String id) =>
      _prefs.setString(_kSkinDetectionSessionId, id);

  Future<void> clearSkinDetectionSessionId() => _prefs.remove(_kSkinDetectionSessionId);

  // ── cart ─────────────────────────────────────────────────────────────────
  Map<String, dynamic>? readCart() {
    final raw = _prefs.getString(_kCart);
    if (raw == null) return null;
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<void> writeCart(Map<String, dynamic> data) =>
      _prefs.setString(_kCart, jsonEncode(data));

  Future<void> clearCart() => _prefs.remove(_kCart);

  // ── orders ────────────────────────────────────────────────────────────────
  List<Map<String, dynamic>> readOrders() {
    final raw = _prefs.getString(_kOrders);
    if (raw == null) return [];
    return (jsonDecode(raw) as List)
        .map((e) => e as Map<String, dynamic>)
        .toList();
  }

  Future<void> writeOrders(List<Map<String, dynamic>> data) =>
      _prefs.setString(_kOrders, jsonEncode(data));

  // ── customers (stylist's customer list, no backend) ────────────────────────
  List<Map<String, dynamic>> readCustomers() {
    final raw = _prefs.getString(_kCustomers);
    if (raw == null) return [];
    return (jsonDecode(raw) as List)
        .map((e) => e as Map<String, dynamic>)
        .toList();
  }

  Future<void> writeCustomers(List<Map<String, dynamic>> data) =>
      _prefs.setString(_kCustomers, jsonEncode(data));

  // ── stylist dashboard (no backend; local counts/summaries) ──────────────────
  Map<String, dynamic> readStylistDashboard() {
    final raw = _prefs.getString(_kStylistDashboard);
    if (raw == null) return _defaultDashboard();
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return _defaultDashboard()..addAll(map);
    } catch (_) {
      return _defaultDashboard();
    }
  }

  static Map<String, dynamic> _defaultDashboard() => {
    'appointments_all': 3,
    'appointments_scheduled': 2,
    'appointments_finished': 1,
    'orders_total': 0,
    'orders_summary': '',
    'appointments_summary': '',
  };

  Future<void> writeStylistDashboard(Map<String, dynamic> data) async {
    final merged = _defaultDashboard()..addAll(data);
    await _prefs.setString(_kStylistDashboard, jsonEncode(merged));
  }

  // ── session app-data: page-setup (React sessionStorage parity) ────────────

  /// Raw JSON string for [token], or null if cache is for another token / missing.
  String? pageSetupCachedPayloadJsonForToken(String token) {
    if (token.isEmpty) return null;
    final active = _prefs.getString(_kPageSetupActiveToken);
    if (active != token) return null;
    return _prefs.getString(_kPageSetupPayload);
  }

  Map<String, dynamic>? readPageSetupJsonForToken(String token) {
    final raw = pageSetupCachedPayloadJsonForToken(token);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> writePageSetupCache(String token, Map<String, dynamic> map) async {
    if (token.isEmpty) return;
    await _prefs.setString(_kPageSetupActiveToken, token);
    await _prefs.setString(_kPageSetupPayload, jsonEncode(map));
  }

  Future<void> clearPageSetupCache() async {
    await _prefs.remove(_kPageSetupActiveToken);
    await _prefs.remove(_kPageSetupPayload);
  }
}

/// Provider for the storage service — depends on the prefs override.
final localStorageServiceProvider = Provider<LocalStorageService>(
  (ref) => LocalStorageService(ref.watch(sharedPreferencesProvider)),
);
