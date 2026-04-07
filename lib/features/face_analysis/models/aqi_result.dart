/// AQI/weather response from GET /api/aqi.
class AqiResult {
  const AqiResult({
    required this.success,
    this.aqi,
    this.uvIndex,
    this.temperature,
    this.location,
    this.category,
    this.latitude,
    this.longitude,
  });

  final bool success;
  final num? aqi;
  final num? uvIndex;
  final num? temperature;
  final String? location;
  final String? category;
  final double? latitude;
  final double? longitude;

  static num? _asNum(dynamic v) {
    if (v == null) return null;
    if (v is num) return v;
    if (v is String) return num.tryParse(v);
    return null;
  }

  factory AqiResult.fromJson(Map<String, dynamic> json) {
    // Backend returns category as object { text, class, color }; use text for display.
    String? categoryStr;
    final cat = json['category'];
    if (cat is String) {
      categoryStr = cat;
    } else if (cat is Map<String, dynamic> && cat['text'] != null) {
      categoryStr = cat['text'] as String;
    }
    return AqiResult(
      success: json['success'] == true,
      aqi: _asNum(json['aqi']),
      uvIndex: _asNum(json['uv_index']),
      temperature: _asNum(json['temperature']),
      location: json['location'] as String?,
      category: categoryStr,
      latitude: json['latitude'] is num ? (json['latitude'] as num).toDouble() : null,
      longitude: json['longitude'] is num ? (json['longitude'] as num).toDouble() : null,
    );
  }

  /// For generate-routine aqi_data payload. Backend expects category as { text, class }, not a string.
  Map<String, dynamic>? toAqiDataPayload() {
    if (!success) return null;
    final Map<String, dynamic>? categoryObj = category != null && category!.isNotEmpty
        ? {
            'text': category!,
            'class': category!.toLowerCase().replaceAll(' ', '-'),
          }
        : null;
    return {
      if (aqi != null) 'aqi': aqi,
      if (categoryObj != null) 'category': categoryObj,
      if (location != null) 'location': location,
      'uv_index': uvIndex,
      'temperature': temperature,
    };
  }
}
