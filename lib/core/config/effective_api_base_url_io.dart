import 'dart:io';

import 'app_config.dart';

/// On Android, 127.0.0.1 is the device; use 10.0.2.2 to reach the host machine.
String get effectiveFaceAnalysisBaseUrl {
  final url = AppConfig.faceAnalysisBaseUrl;
  if (Platform.isAndroid && url.contains('127.0.0.1')) {
    return url.replaceFirst('127.0.0.1', '10.0.2.2');
  }
  return url;
}
