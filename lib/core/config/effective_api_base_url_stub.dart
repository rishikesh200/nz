import 'app_config.dart';

/// Stub: returns config as-is (used when dart:io is not available, e.g. web).
String get effectiveFaceAnalysisBaseUrl => AppConfig.faceAnalysisBaseUrl;
