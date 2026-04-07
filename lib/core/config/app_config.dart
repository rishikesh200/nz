/// App configuration. Face analysis API base URL.
abstract class AppConfig {
  /// Base URL for the face/skin analysis backend (no trailing slash).
  /// Default: local backend. For live: flutter run --dart-define=FACE_ANALYSIS_BASE_URL=https://skinanalyze.nyufaz.com
  ///
  ///
  static const String faceAnalysisBaseUrl = String.fromEnvironment(
    'FACE_ANALYSIS_BASE_URL',
    defaultValue: 'https://skinanalyze.nyufaz.com',
    // defaultValue: 'http://192.168.1.16:5000',
  );

  /// Base URL for dynamic "session app-data" (React saloon parity).
  /// Endpoints are under: `{baseUrl}/{token}/landing-page`, `page-setup`, ...
  /// Match React saloon `SESSION_APP_DATA_BASE` (see `sessionAppData.js`).
  static const String sessionAppDataBaseUrl = String.fromEnvironment(
    'SESSION_APP_DATA_BASE_URL',
    defaultValue: 'https://nyufaz-backend-admin.vercel.app/session/app-data',
  );

  /// Optional manual fallback token when app is not launched from salon backend.
  /// Priority order in app:
  /// 1) URL query token (`app_session_token`)
  /// 2) persisted token in local session
  /// 3) this manual token
  ///
  /// You can set this directly for quick local usage, or via:
  /// flutter run --dart-define=APP_SESSION_TOKEN=your_token_here
  static const String appSessionToken = String.fromEnvironment(
    'APP_SESSION_TOKEN',
    defaultValue:
        'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJ1c2VyX2lkIjo5LCJleHAiOjE3NzA4ODEwMDl9.GJoVxK5KZ-zmkTiIMvRVWEmq9PbxbMDqv1HRriW6i3g',
    // defaultValue: 'PASTE_ONE_VALID_TOKEN_HERE',
  );
}
