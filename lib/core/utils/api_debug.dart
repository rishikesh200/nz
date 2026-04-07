import 'package:flutter/foundation.dart';

const int _kMaxLogBodyLength = 1200;

String _truncate(String s, [int maxLen = _kMaxLogBodyLength]) {
  if (s.length <= maxLen) return s;
  return '${s.substring(0, maxLen)}... (${s.length} chars total)';
}

/// Console debug for all API calls. Use in debug builds only.
void apiLog(String method, String url, {String? message, Map<String, Object?>? extra}) {
  if (!kDebugMode) return;
  final buffer = StringBuffer();
  buffer.write('[API] $method $url');
  if (message != null && message.isNotEmpty) buffer.write(' | $message');
  if (extra != null && extra.isNotEmpty) {
    buffer.write(' | ${extra.entries.map((e) => '${e.key}=${e.value}').join(' ')}');
  }
  // ignore: avoid_print
  print(buffer.toString());
}

/// Log request with optional body (truncated in debug). Body can be redacted for huge payloads (e.g. base64 image).
void apiLogRequest(String method, String url, {Map<String, Object?>? extra, String? requestBody}) {
  if (!kDebugMode) return;
  apiLog(method, url, message: 'REQUEST', extra: extra);
  if (requestBody != null && requestBody.isNotEmpty) {
    // ignore: avoid_print
    print('[API] REQ body: ${_truncate(requestBody)}');
  }
}

/// Log response with optional body (truncated in debug).
void apiLogResponse(String method, String url, int statusCode,
    {String? message, Map<String, Object?>? extra, String? responseBody}) {
  if (!kDebugMode) return;
  apiLog(method, url, message: 'RESPONSE $statusCode${message != null ? ' $message' : ''}', extra: extra);
  if (responseBody != null && responseBody.isNotEmpty) {
    // ignore: avoid_print
    print('[API] RES body: ${_truncate(responseBody)}');
  }
}

void apiLogError(String method, String url, Object error) {
  apiLog(method, url, message: 'ERROR', extra: {'error': error.toString()});
}
