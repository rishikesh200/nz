import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'package:nyufaz/core/config/effective_api_base_url.dart';

class SaloonCustomerException implements Exception {
  SaloonCustomerException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;
  @override
  String toString() => 'SaloonCustomerException($statusCode): $message';
}

class SaloonCustomerLookupResult {
  const SaloonCustomerLookupResult({
    required this.found,
    required this.data,
  });

  final bool found;
  /// Raw payload from backend (includes `saloon_reference` and profile fields).
  final Map<String, dynamic> data;
}

class SaloonCustomerApiClient {
  SaloonCustomerApiClient({String? baseUrl})
    : _baseUrl = (baseUrl ?? effectiveFaceAnalysisBaseUrl).replaceAll(
        RegExp(r'/$'),
        '',
      );

  final String _baseUrl;

  static const String _lookupPath = '/api/salon/customer/lookup';
  static const String _mobileExistsPath = '/api/salon/customer/mobile-exists';

  Future<SaloonCustomerLookupResult> lookupByMobile({
    required String mobileNumber,
  }) async {
    final mobile = mobileNumber.trim();
    final uri = Uri.parse('$_baseUrl$_lookupPath');
    final body = jsonEncode({'mobile_number': mobile});

    final response = await http
        .post(uri, headers: {'Content-Type': 'application/json'}, body: body)
        .timeout(const Duration(seconds: 20));

    final decoded = _safeJsonMap(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SaloonCustomerException(
        (decoded?['error'] as String?)?.trim().isNotEmpty == true
            ? (decoded!['error'] as String).trim()
            : 'Lookup failed',
        statusCode: response.statusCode,
      );
    }

    final found = decoded?['found'] == true;
    return SaloonCustomerLookupResult(
      found: found,
      data: decoded ?? const {},
    );
  }

  Future<bool> mobileExists({required String mobileNumber}) async {
    final mobile = mobileNumber.trim();
    final uri = Uri.parse('$_baseUrl$_mobileExistsPath');
    final body = jsonEncode({'mobile_number': mobile});

    final response = await http
        .post(uri, headers: {'Content-Type': 'application/json'}, body: body)
        .timeout(const Duration(seconds: 20));

    final decoded = _safeJsonMap(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SaloonCustomerException(
        (decoded?['error'] as String?)?.trim().isNotEmpty == true
            ? (decoded!['error'] as String).trim()
            : 'Check failed',
        statusCode: response.statusCode,
      );
    }

    return decoded?['exists'] == true;
  }

  Map<String, dynamic>? _safeJsonMap(String body) {
    try {
      final decoded = jsonDecode(body);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[SaloonCustomerApiClient] Non-JSON response: $e');
      }
      return null;
    }
  }
}

