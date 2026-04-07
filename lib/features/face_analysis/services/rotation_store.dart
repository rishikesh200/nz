import 'package:shared_preferences/shared_preferences.dart';

class RotationStore {
  RotationStore({SharedPreferences? prefs}) : _prefs = prefs;

  static const _keyPrefix = 'face_analysis.rotation_offset_degrees.';

  final SharedPreferences? _prefs;

  Future<int> getOffsetDegreesForCamera(String cameraId) async {
    if (cameraId.trim().isEmpty) return 0;
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    return prefs.getInt('$_keyPrefix$cameraId') ?? 0;
  }

  Future<void> setOffsetDegreesForCamera(String cameraId, int degrees) async {
    if (cameraId.trim().isEmpty) return;
    final normalized = _normalize(degrees);
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    await prefs.setInt('$_keyPrefix$cameraId', normalized);
  }

  int _normalize(int deg) {
    var d = deg % 360;
    if (d < 0) d += 360;
    return switch (d) {
      0 || 90 || 180 || 270 => d,
      _ => 0,
    };
  }
}

