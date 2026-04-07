import 'effective_api_base_url_stub.dart'
    if (dart.library.io) 'effective_api_base_url_io.dart' as impl;

/// Base URL for the face analysis API. On Android emulator, 127.0.0.1 is replaced with 10.0.2.2.
String get effectiveFaceAnalysisBaseUrl => impl.effectiveFaceAnalysisBaseUrl;
