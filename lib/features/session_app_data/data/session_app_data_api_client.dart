import 'dart:convert';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'package:nyufaz/core/config/app_config.dart';
import 'package:nyufaz/features/session_app_data/models/session_app_data_models.dart';

class SessionAppDataApiClient {
  SessionAppDataApiClient({String? baseUrl})
    : _baseUrl = (baseUrl ?? AppConfig.sessionAppDataBaseUrl).replaceAll(
        RegExp(r'/$'),
        '',
      );

  final String _baseUrl;

  Uri _uri(String token, String endpoint) {
    final t = token.trim();
    final e = endpoint.trim().replaceAll(RegExp(r'^/+'), '');
    return Uri.parse('$_baseUrl/${Uri.encodeComponent(t)}/$e');
  }

  Future<Map<String, dynamic>?> _getJson(Uri uri) async {
    try {
      final response = await http
          .get(uri, headers: {'Content-Type': 'application/json'})
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        if (kDebugMode) {
          debugPrint('[AppData][API] GET $uri -> ${response.statusCode}');
        }
        return null;
      }
      final decoded = jsonDecode(response.body);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return {'data': decoded};
    } on TimeoutException catch (e) {
      if (kDebugMode) debugPrint('[AppData][API] GET timeout $uri: $e');
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('[AppData][API] GET error $uri: $e');
      return null;
    }
  }

  /// Raw `page-setup` JSON (for persistence). Prefer this once per load; then parse.
  Future<Map<String, dynamic>?> fetchPageSetupMap(String token) async {
    if (token.trim().isEmpty) return null;
    final map = await _getJson(_uri(token, 'page-setup'));
    return map;
  }

  Future<SessionPageSetup?> fetchPageSetup(String token) async {
    final map = await fetchPageSetupMap(token);
    if (map == null) return null;
    return SessionPageSetup.fromJson(map);
  }

  Future<SessionLandingPage?> fetchLandingPage(String token) async {
    if (token.trim().isEmpty) return null;
    final map = await _getJson(_uri(token, 'landing-page'));
    if (map == null) return null;
    return SessionLandingPage.fromJson(map);
  }

  Future<List<SessionQuestionnaireQuestion>?> fetchQuestionnaire(
    String token,
  ) async {
    if (token.trim().isEmpty) return null;
    final map = await _getJson(_uri(token, 'questionnaire'));
    if (map == null) return null;
    return SessionQuestionnaireQuestion.listFromJson(map);
  }

  Future<SessionSegmentation?> fetchSegmentation(String token) async {
    if (token.trim().isEmpty) return null;
    final map = await _getJson(_uri(token, 'segmentation'));
    if (map == null) return null;
    return SessionSegmentation.fromJson(map);
  }

  Future<SessionSkinGoalConfig?> fetchSkinGoal(String token) async {
    if (token.trim().isEmpty) return null;
    final map = await _getJson(_uri(token, 'skin-goal'));
    if (map == null) return null;
    return SessionSkinGoalConfig.fromJson(map);
  }

  /// `GET .../summary` — `ai_generated_summary`, `download_pdf_template`.
  Future<SessionSummaryAppData> fetchSummaryAppData(String token) async {
    if (token.trim().isEmpty) {
      return SessionSummaryAppData.withoutAppSessionToken;
    }
    final map = await _getJson(_uri(token, 'summary'));
    if (map == null) {
      return const SessionSummaryAppData(fetchSucceeded: false);
    }
    return SessionSummaryAppData.fromJson(map);
  }

  /// `GET .../suggest-product` — limits, `product_suggestion` / `service_suggestion`,
  /// `morning_count` / `evening_count`, `organization_id`.
  Future<SessionSuggestProductConfig?> fetchSuggestProductConfig(String token) async {
    if (token.trim().isEmpty) return null;
    final map = await _getJson(_uri(token, 'suggest-product'));
    if (map == null) return null;
    return SessionSuggestProductConfig.fromJson(map);
  }

  /// `GET .../capture` — React uses this for the “before scan / disclaimer” notice.
  Future<SessionCaptureAppData?> fetchCapture(String token) async {
    if (token.trim().isEmpty) return null;
    final map = await _getJson(_uri(token, 'capture'));
    if (map == null) return null;
    return SessionCaptureAppData.fromJson(map);
  }
}

