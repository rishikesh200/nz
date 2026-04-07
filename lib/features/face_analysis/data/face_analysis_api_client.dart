import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'package:nyufaz/core/config/effective_api_base_url.dart';
import 'package:nyufaz/core/utils/api_debug.dart';
import 'package:nyufaz/features/face_analysis/models/aqi_result.dart';
import 'package:nyufaz/features/face_analysis/models/face_analysis_result.dart';
import 'package:nyufaz/features/face_analysis/models/routine_result.dart';
import 'package:nyufaz/features/products/models/product_model.dart';
import 'package:nyufaz/features/treatments/models/treatment_model.dart';

/// Result of [FaceAnalysisApiClient.fetchStoredConditionDescriptions].
class StoredConditionDescriptionsResult {
  const StoredConditionDescriptionsResult({
    required this.descriptions,
    this.abortPolling = false,
  });

  final Map<String, String> descriptions;

  /// When true, stop polling (e.g. HTTP 404 — invalid session or old server).
  final bool abortPolling;
}

/// Result of [FaceAnalysisApiClient.fetchPreviousSkinAnalysis].
class PreviousSkinAnalysisResult {
  const PreviousSkinAnalysisResult({
    required this.skinLabelScores,
    this.skinScore,
    this.createdAtIso,
    this.name,
  });

  final Map<String, double> skinLabelScores;
  final double? skinScore;
  final String? createdAtIso;
  final String? name;

  bool get hasData => skinLabelScores.isNotEmpty;
}

/// Parsed result for backend product recommendation APIs.
class RecommendedProductsResult {
  const RecommendedProductsResult({
    required this.morning,
    required this.evening,
  });

  final List<ProductModel> morning;
  final List<ProductModel> evening;

  bool get isEmpty => morning.isEmpty && evening.isEmpty;
}

class RecommendedTreatmentsResult {
  const RecommendedTreatmentsResult({required this.treatments});

  final List<TreatmentModel> treatments;
  bool get isEmpty => treatments.isEmpty;
}

/// Client for face/skin analysis backend: detect-skin, AQI, generate-routine, save-analysis.
/// Skin analysis (detect-skin) is never blocked by other calls.
///
/// [appSessionToken] is optional: omit until org / app_link integration; backend
/// allows unbound sessions without it.
class FaceAnalysisApiClient {
  FaceAnalysisApiClient({String? baseUrl})
    : _baseUrl = (baseUrl ?? effectiveFaceAnalysisBaseUrl).replaceAll(
        RegExp(r'/$'),
        '',
      ) {
    if (kDebugMode) {
      // ignore: avoid_print
      print(
        '[API] Base URL: $_baseUrl (backend must be running at this address)',
      );
    }
  }

  final String _baseUrl;
  static const String _detectSkinPath = '/api/salon/detect-skin';
  static const String _aqiPath = '/api/salon/aqi';
  static const String _generateRoutinePath = '/api/salon/generate-routine';
  static const String _skinAgePath = '/api/salon/skin-age';
  static const String _storedDescriptionsPath =
      '/api/salon/get-stored-condition-descriptions';
  static const String _previousSkinAnalysisPath =
      '/api/salon/previous-skin-analysis';
  static const String _sessionPath = '/api/salon/session';
  static const String _saveAnalysisPath = '/api/salon/save-analysis';
  static const String _recommendProductsPath = '/api/salon/recommend-products';
  static const String _storedProductsPath = '/api/salon/get-stored-products';
  static const String _recommendTreatmentsPath = '/api/salon/recommend-treatments';
  static const String _storedTreatmentsPath = '/api/salon/get-stored-treatments';
  static const String _generateReportPdfPath = '/api/salon/generate-report-pdf';
  static const String _sendAnalysisEmailPath = '/api/salon/send-analysis-email';
  static const String _generateConditionDescriptionsPath =
      '/api/salon/generate-condition-descriptions';
  static const String _generateSkinConditionMaskPath =
      '/api/salon/generate-skin-condition-mask';

  /// Same pattern as React [sessionManager.initializeSession]: reuse a stored
  /// `NYUFAZ_ID_*` via GET /api/session, or create with POST /api/session.
  Future<String> ensureSkinAnalysisSession({
    String? storedSessionId,
    String? appSessionToken,
    String? previousSaloonReference,
  }) async {
    final token = appSessionToken?.trim();
    final stored = storedSessionId?.trim();
    if (stored != null &&
        stored.isNotEmpty &&
        looksLikeBackendSkinReference(stored)) {
      final ok = await validateSkinAnalysisSession(
        sessionId: stored,
        appSessionToken: token,
      );
      if (ok) {
        if (kDebugMode) {
          debugPrint('[API] skin session validated session_id=$stored');
        }
        return stored;
      }
      if (kDebugMode) {
        debugPrint('[API] skin session not valid, creating new (had: $stored)');
      }
    }
    return createSkinAnalysisSession(
      appSessionToken: token,
      previousSaloonReference: previousSaloonReference?.trim(),
    );
  }

  /// Backend [resolve_skin_id] accepts only references like `NYUFAZ_ID_1234567890`.
  static bool looksLikeBackendSkinReference(String s) {
    return RegExp(
      r'^[A-Za-z0-9_]+_ID_\d+$',
      caseSensitive: false,
    ).hasMatch(s.trim());
  }

  static Map<String, dynamic>? _decodeJsonMapIsolate(String body) {
    try {
      final decoded = jsonDecode(body);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List> generateReportPdf({
    required Map<String, dynamic> body,
  }) async {
    final uri = Uri.parse('$_baseUrl$_generateReportPdfPath');
    final res = await http
        .post(
          uri,
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 30));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      Map<String, dynamic> parsed = const {};
      try {
        parsed = jsonDecode(res.body) as Map<String, dynamic>;
      } catch (_) {}
      throw Exception(parsed['error'] ?? 'Failed to generate PDF');
    }
    return res.bodyBytes;
  }

  Future<void> sendAnalysisEmail({
    required Map<String, dynamic> body,
  }) async {
    final uri = Uri.parse('$_baseUrl$_sendAnalysisEmailPath');
    final res = await http
        .post(
          uri,
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 30));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      Map<String, dynamic> parsed = const {};
      try {
        parsed = jsonDecode(res.body) as Map<String, dynamic>;
      } catch (_) {}
      throw Exception(parsed['error'] ?? 'Failed to send email');
    }
  }

  /// GET /api/session?session_id=… — matches React session validation.
  Future<bool> validateSkinAnalysisSession({
    required String sessionId,
    String? appSessionToken,
  }) async {
    final qp = <String, String>{'session_id': sessionId};
    if (appSessionToken != null && appSessionToken.isNotEmpty) {
      qp['app_session_token'] = appSessionToken;
    }
    final uri = Uri.parse(
      '$_baseUrl$_sessionPath',
    ).replace(queryParameters: qp);
    try {
      final response = await http
          .get(uri, headers: {'Content-Type': 'application/json'})
          .timeout(const Duration(seconds: 20));
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// POST /api/session — matches React [createNewSessionWithBackend].
  Future<String> createSkinAnalysisSession({
    String? appSessionToken,
    String? previousSaloonReference,
  }) async {
    final uriStr = '$_baseUrl$_sessionPath';
    final body = <String, dynamic>{};
    if (appSessionToken != null && appSessionToken.isNotEmpty) {
      body['app_session_token'] = appSessionToken;
    }
    final prev = previousSaloonReference?.trim();
    if (prev != null && prev.isNotEmpty) {
      body['previous_saloon_reference'] = prev;
    }
    // Backend expects JSON content when Content-Type is application/json.
    // Send {} instead of an empty body to avoid Flask get_json() 400.
    final encoded = jsonEncode(body);
    try {
      final response = await http
          .post(
            Uri.parse(uriStr),
            headers: {'Content-Type': 'application/json'},
            body: encoded,
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200 && response.statusCode != 201) {
        String msg = 'Failed to create skin session (${response.statusCode})';
        try {
          final m = jsonDecode(response.body) as Map<String, dynamic>?;
          if (m?['error'] != null) msg = '${m!['error']}';
        } catch (_) {}
        throw FaceAnalysisException(msg, statusCode: response.statusCode);
      }
      final map = jsonDecode(response.body);
      if (map is! Map) {
        throw FaceAnalysisException(
          'Invalid session response',
          statusCode: null,
        );
      }
      final sid = map['session_id'] ?? map['skin_id'];
      final id = sid is String ? sid.trim() : (sid != null ? '$sid' : '');
      if (id.isEmpty) {
        throw FaceAnalysisException(
          'Missing session_id in response',
          statusCode: null,
        );
      }
      if (kDebugMode) {
        debugPrint('[API] POST /api/session -> $id');
      }
      return id;
    } on FaceAnalysisException {
      rethrow;
    } catch (e) {
      throw FaceAnalysisException(
        'Network error creating session: $e',
        statusCode: null,
      );
    }
  }

  /// GET stored AI condition descriptions (fast; async generation may still be running).
  Future<StoredConditionDescriptionsResult> fetchStoredConditionDescriptions({
    required String sessionId,
    String? appSessionToken,
  }) async {
    if (sessionId.isEmpty) {
      return const StoredConditionDescriptionsResult(descriptions: {});
    }
    final uri = Uri.parse('$_baseUrl$_storedDescriptionsPath').replace(
      queryParameters: {
        'session_id': sessionId,
        if (appSessionToken != null && appSessionToken.isNotEmpty)
          'app_session_token': appSessionToken,
      },
    );
    try {
      final response = await http
          .get(uri, headers: {'Content-Type': 'application/json'})
          .timeout(const Duration(seconds: 20));
      final decoded = jsonDecode(response.body);
      final data = decoded is Map ? Map<String, dynamic>.from(decoded) : null;
      if (response.statusCode != 200 ||
          data == null ||
          data['success'] != true ||
          data['descriptions'] is! Map) {
        if (kDebugMode) {
          final desc = data?['descriptions'];
          debugPrint(
            '[API] get-stored-condition-descriptions HTTP ${response.statusCode} '
            'success=${data?['success']} descriptionsType=${desc?.runtimeType} '
            'bodyLen=${response.body.length}',
          );
        }
        final abort = response.statusCode == 404;
        return StoredConditionDescriptionsResult(
          descriptions: {},
          abortPolling: abort,
        );
      }
      final raw = data['descriptions'] as Map;
      final out = <String, String>{};
      raw.forEach((k, v) {
        out[k.toString()] = v is String ? v : '$v';
      });
      if (kDebugMode) {
        debugPrint(
          '[API] get-stored-condition-descriptions OK keys=${out.keys.toList()} '
          'count=${out.length}',
        );
      }
      return StoredConditionDescriptionsResult(descriptions: out);
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[API] get-stored-condition-descriptions error: $e');
        debugPrintStack(stackTrace: st);
      }
      return const StoredConditionDescriptionsResult(descriptions: {});
    }
  }

  /// POST `/api/salon/generate-condition-descriptions` (Ollama) to generate descriptions.
  /// Should be called in background; failures are non-fatal.
  Future<Map<String, String>> generateConditionDescriptions({
    required Map<String, dynamic> payload,
  }) async {
    final uri = Uri.parse('$_baseUrl$_generateConditionDescriptionsPath');
    try {
      final res = await http
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 60));
      final decoded = jsonDecode(res.body);
      final data = decoded is Map ? Map<String, dynamic>.from(decoded) : null;
      if (res.statusCode != 200 ||
          data == null ||
          data['success'] != true ||
          data['descriptions'] is! Map) {
        return const {};
      }
      final raw = data['descriptions'] as Map;
      final out = <String, String>{};
      raw.forEach((k, v) {
        final key = k.toString();
        final val = v is String ? v : '$v';
        if (key.trim().isNotEmpty && val.trim().isNotEmpty) out[key] = val;
      });
      return out;
    } catch (_) {
      return const {};
    }
  }

  /// POST `/api/salon/generate-skin-condition-mask` to lazily generate one mask.
  /// Returns null when backend fails or does not return a usable mask.
  Future<String?> generateSkinConditionMask({
    required String sessionId,
    required String condition,
    String? appSessionToken,
  }) async {
    final sid = sessionId.trim();
    if (sid.isEmpty) return null;
    final uri = Uri.parse('$_baseUrl$_generateSkinConditionMaskPath');
    try {
      final res = await http
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'session_id': sid,
              'condition': condition,
              if (appSessionToken != null && appSessionToken.trim().isNotEmpty)
                'app_session_token': appSessionToken.trim(),
            }),
          )
          .timeout(const Duration(seconds: 60));
      if (res.statusCode != 200) return null;
      final decoded = jsonDecode(res.body);
      final data = decoded is Map ? Map<String, dynamic>.from(decoded) : null;
      if (data == null || data['success'] != true) return null;
      final mask = data['mask'];
      if (mask is String && mask.trim().isNotEmpty) return mask.trim();
      return null;
    } catch (_) {
      return null;
    }
  }

  /// GET `/api/previous-skin-analysis` for before/after radar comparison.
  /// Returns null on failure; returns empty scores when no previous data exists.
  Future<PreviousSkinAnalysisResult?> fetchPreviousSkinAnalysis({
    required String sessionId,
    String? appSessionToken,
  }) async {
    final sid = sessionId.trim();
    if (sid.isEmpty) return null;
    if (kDebugMode) {
      final tokenPresent =
          appSessionToken != null && appSessionToken.trim().isNotEmpty;
      debugPrint(
        '[PreviousAnalysis] sessionId=$sid tokenPresent=$tokenPresent path=$_previousSkinAnalysisPath',
      );
    }
    final uri = Uri.parse('$_baseUrl$_previousSkinAnalysisPath').replace(
      queryParameters: {
        'session_id': sid,
        if (appSessionToken != null && appSessionToken.trim().isNotEmpty)
          'app_session_token': appSessionToken.trim(),
      },
    );
    try {
      final response = await http
          .get(uri, headers: {'Content-Type': 'application/json'})
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        // React treats "no previous analysis" as an empty previous payload.
        // Some backends return 404 for that case; don't fail the UI.
        if (response.statusCode == 404) {
          return const PreviousSkinAnalysisResult(skinLabelScores: {});
        }
        if (kDebugMode) {
          debugPrint(
            '[PreviousAnalysis][API] HTTP ${response.statusCode} '
            'session_id=$sid body=${response.body}',
          );
        }
        return null;
      }
      final decoded = jsonDecode(response.body);
      final data = decoded is Map ? Map<String, dynamic>.from(decoded) : null;
      if (data == null || data['success'] != true) return null;
      final previous = _extractPreviousAnalysisPayload(data);
      if (kDebugMode) {
        // ignore: avoid_print
        print(
          '[PreviousAnalysis][API] GET $uri '
          'status=${response.statusCode} '
          'success=${data['success']} '
          'previousType=${previous == null ? 'null' : previous.runtimeType}',
        );
      }
      if (previous == null) {
        return const PreviousSkinAnalysisResult(skinLabelScores: {});
      }
      final prev = previous;
      final rawSkinScore =
          prev['skinScore'] ??
          prev['skin_score'] ??
          prev['score'] ??
          prev['final_skin_score'];
      final rawSkinConditions =
          prev['skinConditions'] ??
          prev['skin_conditions'] ??
          prev['condition_scores'] ??
          prev['skin_label_scores'];

      final skinLabelScores = <String, double>{};
      if (rawSkinScore is Map) {
        final skinScoreMap = Map<String, dynamic>.from(rawSkinScore);
        final labelsRaw = skinScoreMap['skin_label_scores'];
        if (labelsRaw is Map) {
          labelsRaw.forEach((k, v) {
            if (v is num) skinLabelScores[k.toString()] = v.toDouble();
          });
        }
        if (skinLabelScores.isEmpty) {
          final condRaw = skinScoreMap['condition_scores'];
          if (condRaw is Map) {
            condRaw.forEach((k, v) {
              if (v is num) skinLabelScores[k.toString()] = v.toDouble();
            });
          }
        }
      }
      if (skinLabelScores.isEmpty && rawSkinConditions is Map) {
        rawSkinConditions.forEach((k, v) {
          if (v is num) {
            skinLabelScores[k.toString()] = v.toDouble();
          } else if (v is Map && v['score'] is num) {
            skinLabelScores[k.toString()] = (v['score'] as num).toDouble();
          }
        });
      }

      double? skinScore;
      if (rawSkinScore is num) {
        skinScore = rawSkinScore.toDouble();
      } else if (rawSkinScore is Map) {
        final scoreMap = Map<String, dynamic>.from(rawSkinScore);
        final rawScore = scoreMap['score'] ?? scoreMap['final_skin_score'];
        if (rawScore is num) skinScore = rawScore.toDouble();
      }

      if (kDebugMode) {
        debugPrint(
          '[PreviousAnalysis] parsed skinLabelScoresCount=${skinLabelScores.length} for session_id=$sid',
        );
      }
      return PreviousSkinAnalysisResult(
        skinLabelScores: skinLabelScores,
        skinScore: skinScore,
        createdAtIso:
            (prev['created_at'] ?? prev['createdAt'] ?? prev['timestamp'])
                as String?,
        name: prev['name'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  /// Accepts multiple backend response shapes and extracts a "previous analysis"
  /// object map when available.
  Map<String, dynamic>? _extractPreviousAnalysisPayload(Map<String, dynamic> data) {
    final candidates = <dynamic>[
      data['previous'],
      data['previous_analysis'],
      data['previousAnalysis'],
      data['data'] is Map
          ? (data['data'] as Map)['previous']
          : null,
      data['data'] is Map
          ? (data['data'] as Map)['previous_analysis']
          : null,
      data['analysis'] is Map
          ? (data['analysis'] as Map)['previous']
          : null,
    ];
    for (final candidate in candidates) {
      if (candidate is Map) return Map<String, dynamic>.from(candidate);
    }
    return null;
  }

  /// POST /api/detect-skin with image (base64 data URL) and age.
  /// Backend creates session if session_id not provided. Returns [FaceAnalysisResult] or throws.
  Future<FaceAnalysisResult> detectSkin({
    required String imageDataUrl,
    required int age,
    String? sessionId,
    double confThreshold = 0.01,
    String? appSessionToken,
    String? skinType,
    List<String>? allowedConditions,
    bool? useOllamaForDescriptions,
    String? masksPolicy,
  }) async {
    final uri = '$_baseUrl$_detectSkinPath';
    final body = <String, dynamic>{'image': imageDataUrl, 'age': age};
    if (sessionId != null && sessionId.isNotEmpty) {
      body['session_id'] = sessionId;
    }
    body['conf_threshold'] = confThreshold;
    if (appSessionToken != null && appSessionToken.isNotEmpty) {
      body['app_session_token'] = appSessionToken;
    }
    if (skinType != null && skinType.isNotEmpty) {
      body['skin_type'] = skinType;
    }
    if (allowedConditions != null && allowedConditions.isNotEmpty) {
      body['allowed_conditions'] = allowedConditions;
    }
    if (useOllamaForDescriptions != null) {
      body['use_ollama_for_descriptions'] = useOllamaForDescriptions;
    }
    if (masksPolicy != null && masksPolicy.isNotEmpty) {
      body['masks_policy'] = masksPolicy;
    }
    final bodyEncoded = jsonEncode(body);
    final reqLogBody = jsonEncode({
      'image': '[base64, ${imageDataUrl.length} chars]',
      'age': age,
      if (sessionId != null && sessionId.isNotEmpty) 'session_id': sessionId,
      'conf_threshold': confThreshold,
    });
    apiLogRequest(
      'POST',
      uri,
      extra: {
        'bodyKeys': body.keys.join(','),
        'age': age,
        'bodyLength': bodyEncoded.length,
      },
      requestBody: reqLogBody,
    );

    final stopwatch = Stopwatch()..start();
    http.Response response;
    try {
      response = await http
          .post(
            Uri.parse(uri),
            headers: {'Content-Type': 'application/json'},
            body: bodyEncoded,
          )
          .timeout(const Duration(seconds: 90));
    } on SocketException catch (e) {
      stopwatch.stop();
      String msg =
          'Cannot reach backend at $uri. Is it running? (python app.py in nyufaz-skin/backend)';
      if (uri.contains('10.0.2.2')) {
        msg =
            'Cannot reach backend. On a physical device use your PC\'s IP: run with '
            '--dart-define=FACE_ANALYSIS_BASE_URL=http://YOUR_PC_IP:5000 (find PC IP with ipconfig)';
      }
      apiLogError('POST', uri, 'SocketException: ${e.message}');
      if (kDebugMode) {
        // ignore: avoid_print
        print('[API] $msg');
      }
      throw FaceAnalysisException(msg, statusCode: null);
    } on TimeoutException catch (e) {
      stopwatch.stop();
      final msg = 'Backend at $uri did not respond in time.';
      apiLogError('POST', uri, 'TimeoutException: $e');
      if (kDebugMode) {
        // ignore: avoid_print
        print('[API] $msg');
      }
      throw FaceAnalysisException(msg, statusCode: null);
    } on Exception catch (e) {
      stopwatch.stop();
      apiLogError('POST', uri, e.toString());
      if (kDebugMode) {
        // ignore: avoid_print
        print('[API] detectSkin failed: $e');
      }
      throw FaceAnalysisException(
        'Network error: ${e.toString()}',
        statusCode: null,
      );
    }
    stopwatch.stop();

    apiLogResponse(
      'POST',
      uri,
      response.statusCode,
      extra: {
        'bodyLength': response.body.length,
        'ms': stopwatch.elapsedMilliseconds,
      },
      responseBody: response.body,
    );

    if (response.statusCode != 200) {
      String message = 'Analysis failed';
      try {
        final map = await compute(_decodeJsonMapIsolate, response.body);
        if (map != null && map['error'] != null) {
          message = map['error'] as String;
        }
      } catch (_) {}
      if (kDebugMode) {
        // ignore: avoid_print
        print(
          '[API][detect-skin] HTTP ${response.statusCode} '
          'error="$message" rawBody=${response.body}',
        );
      }
      apiLogError('POST', uri, message);
      throw FaceAnalysisException(message, statusCode: response.statusCode);
    }

    final map = await compute(_decodeJsonMapIsolate, response.body);
    if (map == null || map['success'] != true) {
      apiLogError('POST', uri, map?['error'] ?? 'Invalid response');
      throw FaceAnalysisException(
        (map?['error'] as String?) ?? 'Invalid response',
        statusCode: response.statusCode,
      );
    }

    apiLogResponse(
      'POST',
      uri,
      response.statusCode,
      message: 'OK',
      extra: {
        'session_id': map['session_id'],
        'detections': map['detections']?.length ?? 0,
        'hasSkinScore': map['skin_score'] != null,
        'hasSkinConditions': map['skin_conditions'] != null,
      },
      responseBody: response.body,
    );
    return FaceAnalysisResult.fromJson(map);
  }

  /// Run skin detection on the provided frontal + optional side captures,
  /// and merge them with React-like logic.
  ///
  /// - Front: normal `detectSkin` (default masks_policy="all")
  /// - Side(s): `detectSkin` with `masks_policy="none"`
  /// - Merge: worst/lowest score per skin condition + keep front mask when
  ///          side doesn't have one, and final_skin_score = min(front,worstSide)
  Future<FaceAnalysisResult> detectSkinWithSideCaptures({
    required String frontImageDataUrl,
    String? leftImageDataUrl,
    String? rightImageDataUrl,
    required int age,
    double confThreshold = 0.01,
    String? sessionId,
    String? appSessionToken,
    String? skinType,
    List<String>? allowedConditions,
    bool? useOllamaForDescriptions,
  }) async {
    // 1) Front call (primary: marked_image + masks)
    final front = await detectSkin(
      imageDataUrl: frontImageDataUrl,
      age: age,
      sessionId: sessionId,
      confThreshold: confThreshold,
      appSessionToken: appSessionToken,
      skinType: skinType,
      allowedConditions: allowedConditions,
      useOllamaForDescriptions: useOllamaForDescriptions,
    );

    final effectiveSessionId =
        (front.sessionId?.trim().isNotEmpty == true) ? front.sessionId!.trim() : sessionId;

    // No sides: return front as-is.
    final sideInputs = <String, String?>{
      'left': leftImageDataUrl,
      'right': rightImageDataUrl,
    };

    // Keep side results keyed so UI can switch between views like React.
    final sideResultsByKey = <String, FaceAnalysisResult>{};
    final futures = <Future<void>>[];
    for (final entry in sideInputs.entries) {
      final key = entry.key; // left/right
      final imgUrl = entry.value;
      if (imgUrl == null) continue;
      futures.add(() async {
        try {
          final side = await detectSkin(
            imageDataUrl: imgUrl,
            age: age,
            sessionId: effectiveSessionId,
            confThreshold: confThreshold,
            appSessionToken: appSessionToken,
            skinType: skinType,
            allowedConditions: allowedConditions,
            useOllamaForDescriptions: useOllamaForDescriptions,
            masksPolicy: 'none',
          );
          sideResultsByKey[key] = side;
        } catch (_) {
          // React skips failed side detections and merges whatever succeeded.
        }
      }());
    }
    if (futures.isNotEmpty) {
      await Future.wait(futures);
    }

    if (sideResultsByKey.isEmpty) return front;

    return _mergeSkinResults(front: front, sideResultsByKey: sideResultsByKey);
  }

  static FaceAnalysisResult _mergeSkinResults({
    required FaceAnalysisResult front,
    required Map<String, FaceAnalysisResult> sideResultsByKey,
  }) {
    final sideResults = sideResultsByKey.values.toList(growable: false);

    // Merge detections: worst(lowest) score wins per class_name.
    final byClassName = <String, SkinDetectionItem>{};
    void considerDet(SkinDetectionItem d) {
      final name = d.className;
      if (name.isEmpty) return;
      final current = byClassName[name];
      final dScore = d.score ?? 100.0;
      final currentScore = current?.score ?? 100.0;
      if (current == null || dScore < currentScore) {
        byClassName[name] = d;
      }
    }

    for (final d in front.detections) {
      considerDet(d);
    }
    for (final sr in sideResults) {
      for (final d in sr.detections) {
        considerDet(d);
      }
    }
    final mergedDetections = byClassName.values.toList();

    // Merge skin conditions: worst(lowest) score wins per condition key.
    final mergedConditions = <String, SkinConditionItem>{};
    if (front.skinConditions != null) {
      mergedConditions.addAll(front.skinConditions!);
    }

    for (final sr in sideResults) {
      final sc = sr.skinConditions;
      if (sc == null || sc.isEmpty) continue;
      for (final entry in sc.entries) {
        final key = entry.key;
        final sideItem = entry.value;
        final existing = mergedConditions[key];
        if (existing == null) {
          mergedConditions[key] = sideItem;
          continue;
        }

        final sideScore = sideItem.score;
        final existingScore = existing.score;
        if (sideScore < existingScore) {
          // Keep front mask if side has none.
          final maskToKeep = existing.maskDataUrl != null && sideItem.maskDataUrl == null
              ? existing.maskDataUrl
              : sideItem.maskDataUrl;
          mergedConditions[key] = SkinConditionItem(
            score: sideScore,
            maskDataUrl: maskToKeep,
          );
        }
      }
    }

    // Merge skin score: final = min(front.final, worstSide.final)
    final frontScore = front.skinScore?.finalSkinScore;
    double? worstSideScore;
    for (final sr in sideResults) {
      final s = sr.skinScore?.finalSkinScore;
      if (s == null) continue;
      if (worstSideScore == null) {
        worstSideScore = s;
      } else {
        worstSideScore = math.min(worstSideScore, s);
      }
    }

    final mergedScoreVal = (frontScore == null)
        ? worstSideScore
        : worstSideScore == null
            ? frontScore
            : math.min(frontScore, worstSideScore);

    SkinScoreResult? mergedSkinScore;
    if (front.skinScore != null && mergedScoreVal != null) {
      mergedSkinScore = SkinScoreResult(
        finalSkinScore: mergedScoreVal,
        grade: front.skinScore!.grade,
        skinLabelScores: front.skinScore!.skinLabelScores,
      );
    } else if (front.skinScore == null && mergedScoreVal != null) {
      mergedSkinScore = SkinScoreResult(
        finalSkinScore: mergedScoreVal,
        grade: null,
        skinLabelScores: null,
      );
    }

    // Match React's "worst score wins" behavior for the annotated/marked image.
    // Prefer the capture (front/side) with the lowest final_skin_score.
    FaceAnalysisResult worstMarkedSource = front;
    double? worstMarkedScore = front.skinScore?.finalSkinScore;
    for (final sr in sideResults) {
      final s = sr.skinScore?.finalSkinScore;
      if (s == null) continue;
      if (worstMarkedScore == null || s < worstMarkedScore) {
        worstMarkedScore = s;
        worstMarkedSource = sr;
      }
    }

    // Side view payload for UI switching (front/left/right).
    final sideMarkedImageDataUrls = sideResultsByKey.map(
      (key, value) => MapEntry(key, value.markedImageDataUrl),
    );
    final sideDetectionsByKey = sideResultsByKey.map(
      (key, value) => MapEntry(key, value.detections),
    );

    var aiPending = front.aiConditionDescriptionsPending;
    Map<String, String>? aiDesc = front.aiConditionDescriptions;
    for (final sr in sideResults) {
      if (sr.aiConditionDescriptionsPending) aiPending = true;
      final sd = sr.aiConditionDescriptions;
      if (sd != null && sd.isNotEmpty) {
        aiDesc = {...?aiDesc, ...sd};
      }
    }

    // Preserve pipeline face-region shapes from front + each side (React saloon overlays).
    final mergedSideFaceShapes = <String, FaceShapes>{};
    for (final e in sideResultsByKey.entries) {
      final fs = e.value.faceShapes;
      if (fs != null) mergedSideFaceShapes[e.key] = fs;
    }

    return FaceAnalysisResult(
      sessionId: front.sessionId,
      markedImageDataUrl: worstMarkedSource.markedImageDataUrl.isNotEmpty
          ? worstMarkedSource.markedImageDataUrl
          : front.markedImageDataUrl,
      detections: mergedDetections,
      skinScore: mergedSkinScore,
      skinConditions: mergedConditions.isEmpty ? null : mergedConditions,
      totalDetections: mergedDetections.length,
      aiConditionDescriptions: aiDesc,
      aiConditionDescriptionsPending: aiPending,
      frontMarkedImageDataUrl: front.markedImageDataUrl,
      sideMarkedImageDataUrls: sideMarkedImageDataUrls,
      frontDetections: front.detections,
      sideDetectionsByKey: sideDetectionsByKey,
      faceShapes: front.faceShapes,
      sideFaceShapesByKey:
          mergedSideFaceShapes.isEmpty ? null : mergedSideFaceShapes,
    );
  }

  /// GET /api/aqi – AQI, UV, temperature. Does not block skin analysis.
  /// Returns null on failure or missing location.
  Future<AqiResult?> getAqi(double latitude, double longitude) async {
    final uri = Uri.parse(_baseUrl + _aqiPath).replace(
      queryParameters: {
        'latitude': latitude.toString(),
        'longitude': longitude.toString(),
      },
    );
    apiLogRequest(
      'GET',
      uri.toString(),
      extra: {'latitude': latitude, 'longitude': longitude},
      requestBody: 'query: latitude=$latitude, longitude=$longitude',
    );
    try {
      final response = await http
          .get(uri, headers: {'Content-Type': 'application/json'})
          .timeout(const Duration(seconds: 15));
      final body = response.body;
      apiLogResponse(
        'GET',
        uri.toString(),
        response.statusCode,
        extra: {
          'bodyLength': body.length,
          'success': body.contains('"success":true'),
        },
        responseBody: body,
      );
      if (kDebugMode && body.length < 500) {
        apiLog(
          'GET',
          uri.toString(),
          message: 'AQI body',
          extra: {'raw': body},
        );
      }
      final map = jsonDecode(body) as Map<String, dynamic>?;
      if (map == null) {
        apiLogError('GET', uri.toString(), 'Response is not JSON object');
        return null;
      }
      if (map['success'] != true) {
        apiLogError('GET', uri.toString(), map['error'] ?? 'success: false');
        return null;
      }
      final result = AqiResult.fromJson(map);
      apiLogResponse(
        'GET',
        uri.toString(),
        response.statusCode,
        message: 'OK',
        extra: {
          'aqi': result.aqi,
          'uv_index': result.uvIndex,
          'temperature': result.temperature,
          'location': result.location,
        },
      );
      return result;
    } catch (e, st) {
      apiLogError('GET', uri.toString(), e);
      if (kDebugMode) debugPrintStack(stackTrace: st);
      return null;
    }
  }

  /// Sanitize values for JSON: replace NaN/Infinity with null so server never gets invalid numbers.
  static dynamic _sanitizeJson(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.isFinite ? value : null;
    if (value is List) return value.map(_sanitizeJson).toList();
    if (value is Map) {
      return value.map((k, v) => MapEntry(k.toString(), _sanitizeJson(v)));
    }
    return value;
  }

  /// POST /api/skin-age – compute skin age from captured image only.
  /// This avoids backend generate-routine save-time issues while still showing skin age.
  Future<num?> computeSkinAge({
    required String capturedImageDataUrl,
    required int age,
  }) async {
    final uriStr = '$_baseUrl$_skinAgePath';
    final body = <String, dynamic>{
      'captured_image': capturedImageDataUrl,
      'age': age,
    };
    final bodyEncoded = jsonEncode(_sanitizeJson(body));

    apiLogRequest(
      'POST',
      uriStr,
      extra: {
        'bodyKeys': body.keys.join(','),
        'bodyLength': bodyEncoded.length,
      },
      requestBody: bodyEncoded,
    );

    try {
      final response = await http
          .post(
            Uri.parse(uriStr),
            headers: {'Content-Type': 'application/json'},
            body: bodyEncoded,
          )
          .timeout(const Duration(seconds: 60));

      final responseBody = response.body;
      apiLogResponse(
        'POST',
        uriStr,
        response.statusCode,
        extra: {'bodyLength': responseBody.length},
        responseBody: responseBody,
      );

      if (response.statusCode != 200) return null;
      final map = jsonDecode(responseBody) as Map<String, dynamic>?;
      if (map == null || map['success'] != true) return null;

      final skinAge = map['skin_age'];
      if (skinAge is num) return skinAge;
      if (skinAge is Map<String, dynamic> && skinAge['skin_age'] is num) {
        return skinAge['skin_age'] as num;
      }
      return null;
    } catch (e, st) {
      apiLogError('POST', uriStr, e);
      if (kDebugMode) debugPrintStack(stackTrace: st);
      return null;
    }
  }

  /// POST /api/generate-routine – AI summary and routine. Matches React frontend body shape.
  Future<RoutineResult?> generateRoutine({
    required String? sessionId,
    required FaceAnalysisResult faceResult,
    required Map<String, dynamic> userData,
    required List<String> skinGoals,
    AqiResult? aqiData,
    String? capturedImageDataUrl,
    int productSuggestLimit = 4,

    /// Saloon: `ai_generated_summary` (token present → only true when app-data says yes).
    required bool aiGeneratedSummary,

    /// When non-null and non-empty, only detections whose [SkinDetectionItem.className] is included (segmentation).
    Set<String>? allowedDetectionClassNames,

    /// When false, the backend won't try to resolve/save by session/skin_reference.
    bool includeSessionIdForLookup = true,
    String? appSessionToken,
    bool? useOllamaForRoutine,
    bool? useOllamaForSummary,

    /// Merged into `skin_goal_data` after `goals` (React passes flow state; often just `{ goals }`).
    Map<String, dynamic>? skinGoalDataExtras,
  }) async {
    final uriStr = '$_baseUrl$_generateRoutinePath';
    // Match React: detections with class_id, class_name, className, confidence, score (no bbox to avoid issues)
    var rawDetections = faceResult.detections;
    if (allowedDetectionClassNames != null && allowedDetectionClassNames.isNotEmpty) {
      rawDetections = rawDetections
          .where((d) => allowedDetectionClassNames.contains(d.className))
          .toList();
    }
    final detections = rawDetections
        .map(
          (d) => {
            'class_id': d.classId,
            'class_name': d.className,
            'className': d.className,
            'confidence': _sanitizeJson(d.confidence),
            'score': _sanitizeJson(d.score ?? d.confidence),
          },
        )
        .toList();
    // Match React: skin_score object with score, final_skin_score, grade, condition_scores, skin_label_scores
    final skinScore = faceResult.skinScore != null
        ? {
            'score': _sanitizeJson(faceResult.skinScore!.finalSkinScore),
            'final_skin_score': _sanitizeJson(
              faceResult.skinScore!.finalSkinScore,
            ),
            'grade': faceResult.skinScore!.grade,
            'condition_scores': _sanitizeJson(
              faceResult.skinScore!.skinLabelScores,
            ),
            'skin_label_scores': _sanitizeJson(
              faceResult.skinScore!.skinLabelScores,
            ),
          }
        : null;

    // Match React: skin_conditions without heavy mask payload.
    // Backend only needs scores; masks are omitted to avoid large request bodies.
    final skinConditions = faceResult.skinConditions != null
        ? faceResult.skinConditions!.map(
            (key, value) => MapEntry(key, {'score': value.score}),
          )
        : null;
    // Match React: user_data spread + session_id
    final userDataPayload = <String, dynamic>{
      ...userData,
      if (includeSessionIdForLookup && sessionId != null)
        'session_id': sessionId,
    };
    // Match saloon flow: `skin_goal_data` is at least `{ goals }`; extras optional.
    final skinGoalDataPayload = <String, dynamic>{
      'goals': skinGoals,
      if (skinGoalDataExtras != null) ...skinGoalDataExtras,
    };
    // Match React: aqi_data shape when present
    final aqiPayload = aqiData?.toAqiDataPayload();

    final body = <String, dynamic>{
      'detections': detections,
      'skin_score': skinScore,
      'skin_conditions': skinConditions,
      'skin_goals': skinGoals,
      'user_data': userDataPayload,
      'skin_goal_data': skinGoalDataPayload,
      'aqi_data': aqiPayload,
      if (includeSessionIdForLookup && sessionId != null)
        'session_id': sessionId,
      if (includeSessionIdForLookup &&
          capturedImageDataUrl != null &&
          capturedImageDataUrl.isNotEmpty)
        'captured_image': capturedImageDataUrl,
      'ai_generated_summary': aiGeneratedSummary,
      'product_suggest_limit': productSuggestLimit,
      if (appSessionToken != null && appSessionToken.isNotEmpty)
        'app_session_token': appSessionToken,
      if (useOllamaForRoutine != null)
        'use_ollama_for_routine': useOllamaForRoutine,
      if (useOllamaForSummary != null)
        'use_ollama_for_summary': useOllamaForSummary,
    };
    final bodySanitized = _sanitizeJson(body) as Map<String, dynamic>;
    final bodyEncoded = jsonEncode(bodySanitized);
    apiLogRequest(
      'POST',
      uriStr,
      extra: {
        'bodyKeys': body.keys.join(','),
        'bodyLength': bodyEncoded.length,
        'detectionsCount': detections.length,
        'skinGoalsCount': skinGoals.length,
      },
      requestBody: bodyEncoded,
    );
    try {
      final response = await http
          .post(
            Uri.parse(uriStr),
            headers: {'Content-Type': 'application/json'},
            body: bodyEncoded,
          )
          .timeout(const Duration(seconds: 60));
      final responseBody = response.body;
      apiLogResponse(
        'POST',
        uriStr,
        response.statusCode,
        extra: {
          'bodyLength': responseBody.length,
          'success': responseBody.contains('"success":true'),
        },
        responseBody: responseBody,
      );
      // Server may return 500 with HTML error page — do not jsonDecode non-200 or non-JSON.
      if (response.statusCode != 200) {
        apiLogError(
          'POST',
          uriStr,
          'HTTP ${response.statusCode} (server error; body may be HTML)',
        );
        return null;
      }
      Map<String, dynamic>? map;
      try {
        map = jsonDecode(responseBody) as Map<String, dynamic>?;
      } catch (e) {
        apiLogError(
          'POST',
          uriStr,
          'Response is not JSON (server may have returned error page)',
        );
        if (kDebugMode && responseBody.isNotEmpty) {
          final preview = responseBody.length > 300
              ? '${responseBody.substring(0, 300)}...'
              : responseBody;
          apiLog('POST', uriStr, message: 'raw body', extra: {'body': preview});
        }
        return null;
      }
      if (map == null) {
        apiLogError('POST', uriStr, 'Response is not JSON object');
        return null;
      }
      if (map['success'] != true) {
        apiLogError('POST', uriStr, map['error'] ?? 'success: false');
        return null;
      }
      final result = RoutineResult.fromJson(map);
      apiLogResponse(
        'POST',
        uriStr,
        response.statusCode,
        message: 'OK',
        extra: {
          'summaryLength': result.summary.length,
          'morningSteps': result.morning.length,
          'eveningSteps': result.evening.length,
        },
        responseBody: responseBody,
      );
      return result;
    } catch (e, st) {
      apiLogError('POST', uriStr, e);
      if (kDebugMode) debugPrintStack(stackTrace: st);
      return null;
    }
  }

  /// POST `/api/save-analysis` to persist detection/user snapshot (React parity).
  /// Returns true on success, false on any non-200/failure.
  Future<bool> saveAnalysis({
    required String sessionId,
    required FaceAnalysisResult faceResult,
    String? name,
    String? mobileNumber,
    String? email,
    String? gender,
    String? skinType,
    int? age,
    String? appSessionToken,
  }) async {
    final sid = sessionId.trim();
    if (sid.isEmpty) return false;
    if (kDebugMode) {
      final mobilePresent =
          mobileNumber != null && mobileNumber.trim().isNotEmpty;
      final tokenPresent =
          appSessionToken != null && appSessionToken.trim().isNotEmpty;
      debugPrint(
        '[SaveAnalysis] sessionId=$sid mobilePresent=$mobilePresent tokenPresent=$tokenPresent',
      );
    }
    final detections = faceResult.detections
        .map(
          (d) => {
            'class_id': d.classId,
            'class_name': d.className,
            'className': d.className,
            'confidence': _sanitizeJson(d.confidence),
            'score': _sanitizeJson(d.score ?? d.confidence),
          },
        )
        .toList();
    final scoresOnly = <String, Map<String, double>>{};
    faceResult.skinConditions?.forEach((k, v) {
      scoresOnly[k] = {'score': v.score};
    });
    final body = <String, dynamic>{
      'session_id': sid,
      'skin_id': sid,
      'skin_data': {
        'detections': detections,
        'skinScore': faceResult.skinScore != null
            ? {
                'score': _sanitizeJson(faceResult.skinScore!.finalSkinScore),
                'final_skin_score': _sanitizeJson(
                  faceResult.skinScore!.finalSkinScore,
                ),
                'grade': faceResult.skinScore!.grade,
                'skin_label_scores': _sanitizeJson(
                  faceResult.skinScore!.skinLabelScores,
                ),
              }
            : null,
        'skinConditions': scoresOnly.isNotEmpty ? scoresOnly : null,
      },
      if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
      if (mobileNumber != null && mobileNumber.trim().isNotEmpty)
        'mobile_number': mobileNumber.trim(),
      if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
      if (gender != null && gender.trim().isNotEmpty) 'gender': gender.trim(),
      if (skinType != null && skinType.trim().isNotEmpty)
        'skin_type': skinType.trim(),
      if (age != null) 'age': age,
      if (appSessionToken != null && appSessionToken.trim().isNotEmpty)
        'app_session_token': appSessionToken.trim(),
    };
    final uriStr = '$_baseUrl$_saveAnalysisPath';
    try {
      final response = await http
          .post(
            Uri.parse(uriStr),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(_sanitizeJson(body)),
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        if (kDebugMode) {
          debugPrint(
            '[API] save-analysis HTTP ${response.statusCode} body=${response.body}',
          );
        }
        return false;
      }
      return true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[API] save-analysis error: $e');
      }
      return false;
    }
  }

  /// POST `/api/recommend-products` then parse into app ProductModel lists.
  Future<RecommendedProductsResult?> recommendProducts({
    required String sessionId,
    required double finalSkinScore,
    required String skinGrade,
    required Map<String, double> conditionScores,
    required List<String> detectedConditions,
    int? age,
    String? skinType,
    int? productSuggestLimit,
    int? morningCount,
    int? eveningCount,
    String? appSessionToken,
    String? organizationId,
  }) async {
    final sid = sessionId.trim();
    if (sid.isEmpty) return null;
    final body = <String, dynamic>{
      'session_id': sid,
      'skin_id': sid,
      'final_skin_score': finalSkinScore,
      'skin_grade': skinGrade,
      'condition_scores': conditionScores,
      'detected_conditions': detectedConditions,
      if (age != null) 'age': age,
      if (skinType != null && skinType.trim().isNotEmpty) 'skin_type': skinType.trim(),
      if (productSuggestLimit != null && productSuggestLimit >= 1)
        'product_suggest_limit': productSuggestLimit,
      if (morningCount != null && morningCount >= 1) 'morning_count': morningCount,
      if (eveningCount != null && eveningCount >= 1) 'evening_count': eveningCount,
      if (organizationId != null && organizationId.trim().isNotEmpty)
        'organization_id': organizationId.trim(),
      if (appSessionToken != null && appSessionToken.trim().isNotEmpty)
        'app_session_token': appSessionToken.trim(),
    };
    try {
      final response = await http
          .post(
            Uri.parse('$_baseUrl$_recommendProductsPath'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      final data = decoded is Map ? Map<String, dynamic>.from(decoded) : null;
      if (data == null || data['success'] != true) return null;
      final rec = data['recommended_products'];
      if (rec is! Map) return const RecommendedProductsResult(morning: [], evening: []);
      final morning = _parseProductList(rec['morning']);
      final evening = _parseProductList(rec['evening']);
      return RecommendedProductsResult(morning: morning, evening: evening);
    } catch (_) {
      return null;
    }
  }

  /// GET `/api/get-stored-products/<sessionId>` and parse if present.
  Future<RecommendedProductsResult?> fetchStoredProducts({
    required String sessionId,
    String? appSessionToken,
    String? organizationId,
  }) async {
    final sid = sessionId.trim();
    if (sid.isEmpty) return null;
    final uri = Uri.parse('$_baseUrl$_storedProductsPath/$sid').replace(
      queryParameters: {
        if (appSessionToken != null && appSessionToken.trim().isNotEmpty)
          'app_session_token': appSessionToken.trim(),
        if (organizationId != null && organizationId.trim().isNotEmpty)
          'organization_id': organizationId.trim(),
      },
    );
    try {
      final response = await http
          .get(uri, headers: {'Content-Type': 'application/json'})
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      final data = decoded is Map ? Map<String, dynamic>.from(decoded) : null;
      if (data == null || data['success'] != true) return null;
      final rec = data['recommended_products'];
      if (rec is! Map) return const RecommendedProductsResult(morning: [], evening: []);
      return RecommendedProductsResult(
        morning: _parseProductList(rec['morning']),
        evening: _parseProductList(rec['evening']),
      );
    } catch (_) {
      return null;
    }
  }

  List<ProductModel> _parseProductList(dynamic rawList) {
    if (rawList is! List) return const [];
    final out = <ProductModel>[];
    for (var i = 0; i < rawList.length; i++) {
      final item = rawList[i];
      if (item is! Map) continue;
      final raw = Map<String, dynamic>.from(item);
      // Stored cart/order shapes can be `{product: {...}, quantity: n}`.
      final source = raw['product'] is Map
          ? Map<String, dynamic>.from(raw['product'])
          : raw;
      out.add(ProductModel.fromBackendJson(source, fallbackId: 'p_${i + 1}'));
    }
    return out;
  }

  Future<RecommendedTreatmentsResult?> fetchStoredTreatments({
    required String sessionId,
    String? appSessionToken,
    String? organizationId,
  }) async {
    final sid = sessionId.trim();
    if (sid.isEmpty) return null;
    final uri = Uri.parse('$_baseUrl$_storedTreatmentsPath/$sid').replace(
      queryParameters: {
        if (appSessionToken != null && appSessionToken.trim().isNotEmpty)
          'app_session_token': appSessionToken.trim(),
        if (organizationId != null && organizationId.trim().isNotEmpty)
          'organization_id': organizationId.trim(),
      },
    );
    try {
      final response = await http
          .get(uri, headers: {'Content-Type': 'application/json'})
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      final data = decoded is Map ? Map<String, dynamic>.from(decoded) : null;
      if (data == null || data['success'] != true) return null;
      final raw = data['recommended_treatments'];
      return RecommendedTreatmentsResult(treatments: _parseTreatmentList(raw));
    } catch (_) {
      return null;
    }
  }

  Future<RecommendedTreatmentsResult?> recommendTreatments({
    required String sessionId,
    required Map<String, double> conditionScores,
    required List<String> detectedConditions,
    required List<String> skinGoals,
    String? appSessionToken,
    int? treatmentSuggestLimit,
    String? organizationId,
  }) async {
    final sid = sessionId.trim();
    if (sid.isEmpty) return null;
    final body = <String, dynamic>{
      'session_id': sid,
      'condition_scores': conditionScores,
      'detected_conditions': detectedConditions,
      'skin_goals': skinGoals,
      'skin_goal_data': {
        'goals': skinGoals,
        'moisturize_daily': true,
        'use_sunscreen': true,
        'prefer_chemical_peels': false,
      },
      if (treatmentSuggestLimit != null)
        'treatment_suggest_limit': treatmentSuggestLimit,
      if (organizationId != null && organizationId.trim().isNotEmpty)
        'organization_id': organizationId.trim(),
      if (appSessionToken != null && appSessionToken.trim().isNotEmpty)
        'app_session_token': appSessionToken.trim(),
    };
    try {
      final response = await http
          .post(
            Uri.parse('$_baseUrl$_recommendTreatmentsPath'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      final data = decoded is Map ? Map<String, dynamic>.from(decoded) : null;
      if (data == null || data['success'] != true) return null;
      final raw = data['recommended_treatments'];
      return RecommendedTreatmentsResult(treatments: _parseTreatmentList(raw));
    } catch (_) {
      return null;
    }
  }

  List<TreatmentModel> _parseTreatmentList(dynamic rawList) {
    if (rawList is! List) return const [];
    final out = <TreatmentModel>[];
    for (var i = 0; i < rawList.length; i++) {
      final item = rawList[i];
      if (item is! Map) continue;
      out.add(
        TreatmentModel.fromBackendJson(
          Map<String, dynamic>.from(item),
          fallbackId: 't_${i + 1}',
        ),
      );
    }
    return out;
  }
}

class FaceAnalysisException implements Exception {
  FaceAnalysisException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => 'FaceAnalysisException: $message';
}
