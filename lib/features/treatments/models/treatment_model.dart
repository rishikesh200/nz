/// Single treatment for AI Recommended Treatment screen.
class TreatmentModel {
  const TreatmentModel({
    required this.id,
    required this.name,
    required this.price,
    this.salePrice,
    this.discount,
    required this.imagePath,
    required this.treats,
    required this.goals,
    this.majorUsp,
    this.aboutTreatment,
    this.suggestedForWording,
    this.suggestedForConditions,
    this.description,
  });

  final String id;
  final String name;
  /// Net base price in rupees (React: `net_price` / `amount`).
  final int price;

  /// Sale price in rupees (React: `sale_price`).
  final int? salePrice;

  /// Discount value (React interprets as fraction / percent / currency off).
  final double? discount;

  final String imagePath;
  final List<String> treats;
  final List<String> goals;

  /// Major USP shown as "Key benefit" in detail screen (React: `major_usp`).
  final String? majorUsp;

  /// Long form content in detail screen (React: `about_treatment`).
  final String? aboutTreatment;

  /// Why recommended text (React: `suggested_for_wording`, may include
  /// `(score: N)`).
  final String? suggestedForWording;

  final List<String>? suggestedForConditions;

  final String? description;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'price': price,
        'salePrice': salePrice,
        'discount': discount,
        'imagePath': imagePath,
        'treats': treats,
        'goals': goals,
        'majorUsp': majorUsp,
        'aboutTreatment': aboutTreatment,
        'suggestedForWording': suggestedForWording,
        'suggestedForConditions': suggestedForConditions,
        'description': description,
      };

  factory TreatmentModel.fromJson(Map<String, dynamic> json) => TreatmentModel(
        id: json['id'] as String,
        name: json['name'] as String,
        price: _parsePriceToRupees(json['price'] ?? json['amount'] ?? 0),
        salePrice: _parsePriceToRupeesNullable(
          json['salePrice'] ?? json['sale_price'],
        ),
        discount: _parseDoubleNullable(json['discount']),
        imagePath: json['imagePath'] as String,
        treats: List<String>.from(json['treats'] as List),
        goals: List<String>.from(json['goals'] as List),
        majorUsp: json['majorUsp'] as String?,
        aboutTreatment: json['aboutTreatment'] as String?,
        suggestedForWording: json['suggestedForWording'] as String?,
        suggestedForConditions:
            (json['suggestedForConditions'] as List?)
                ?.map((e) => e?.toString())
                .whereType<String>()
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .toList(),
        description: json['description'] as String?,
      );

  factory TreatmentModel.fromBackendJson(
    Map<String, dynamic> json, {
    required String fallbackId,
  }) {
    final name = (json['treatment'] ?? json['name'] ?? 'Treatment').toString();
    final netPriceRaw =
        json['net_price'] ?? json['amount'] ?? json['price'] ?? 0;
    final price = _parsePriceToRupees(netPriceRaw);

    final salePrice = _parsePriceToRupeesNullable(json['sale_price']);
    final discount = _parseDoubleNullable(json['discount']);
    final imageUrl = (json['image_url'] ?? json['imageUrl'] ?? '').toString();

    final majorUsp = json['major_usp']?.toString();
    final aboutTreatment = json['about_treatment']?.toString();
    final suggestedForWording = json['suggested_for_wording']?.toString();
    final suggestedForConditions = _toStringList(
      json['suggested_for_conditions'] ?? json['suggestedForConditions'],
    );

    return TreatmentModel(
      id: (json['id'] ?? json['treatment_id'] ?? fallbackId).toString(),
      name: name,
      price: price,
      salePrice: salePrice,
      discount: discount,
      imagePath: imageUrl.isNotEmpty
          ? imageUrl
          : 'assets/images/treatments/Detan Treatment.png',
      treats: _toStringList(json['conditions']),
      goals: _toStringList(json['skin_goals']),
      majorUsp: majorUsp,
      aboutTreatment: aboutTreatment,
      suggestedForWording: suggestedForWording,
      suggestedForConditions: suggestedForConditions,
      description: (json['about_treatment'] ??
              json['description'] ??
              json['major_usp'] ??
              json['suggested_for_wording'])
          ?.toString(),
    );
  }

  static List<String> _toStringList(dynamic value) {
    if (value is! List) return const [];
    return value
        .map((e) => e?.toString().trim() ?? '')
        .where((e) => e.isNotEmpty)
        .toList();
  }

  static int _parsePriceToRupees(dynamic raw) {
    if (raw == null) return 0;
    if (raw is num) return raw.toInt();
    final s = raw.toString().trim();
    if (s.isEmpty) return 0;
    final cleaned = s.replaceAll(RegExp(r'[^0-9.]'), '');
    if (cleaned.isEmpty) return 0;
    final asDouble = double.tryParse(cleaned);
    if (asDouble == null) return 0;
    return asDouble.round();
  }

  static int? _parsePriceToRupeesNullable(dynamic raw) {
    if (raw == null) return null;
    final s = raw.toString().trim();
    if (s.isEmpty) return null;
    return _parsePriceToRupees(raw);
  }

  static double? _parseDoubleNullable(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) return raw.toDouble();
    final s = raw.toString().trim();
    if (s.isEmpty) return null;
    final cleaned = s.replaceAll(RegExp(r'[^0-9.\-]'), '');
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  bool get hasDiscount {
    final d = discount;
    final sale = salePrice;
    if (d == null || d <= 0) return false;
    if (sale == null || sale <= 0) return false;
    return sale < unitNetPrice;
  }

  int get unitNetPrice => price;

  int get unitSalePrice =>
      hasDiscount && salePrice != null && salePrice! > 0 ? salePrice! : price;

  String? get majorUspPlainText {
    final raw = majorUsp;
    if (raw == null) return null;
    final plain = _htmlToPlainText(raw);
    return plain.trim().isEmpty ? null : plain.trim();
  }

  String? get aboutTreatmentPlainText {
    final raw = aboutTreatment;
    if (raw == null) return null;
    final plain = _htmlToPlainText(raw);
    return plain.trim().isEmpty ? null : plain.trim();
  }

  String? get descriptionPlainText {
    final raw = description;
    if (raw == null) return null;
    final plain = _htmlToPlainText(raw);
    return plain.trim().isEmpty ? null : plain.trim();
  }

  String? get suggestedForWordingPlainText {
    final raw = suggestedForWording;
    if (raw == null) return null;
    final plain = _htmlToPlainText(raw);
    return plain.trim().isEmpty ? null : plain.trim();
  }

  String? get whyRecommendedNormalizedText {
    final text = suggestedForWordingPlainText;
    if (text == null || text.isEmpty) return null;
    return normalizeWhyRecommendedText(text);
  }

  /// React: normalize `(score: N)` into `(Critical|Moderate|Fair|Good|Excellent)`.
  static String normalizeWhyRecommendedText(String text) {
    String getScoreDisplayLabel(int n) {
      if (n >= 0 && n <= 39) return 'Critical';
      if (n >= 40 && n <= 59) return 'Moderate';
      if (n >= 60 && n <= 74) return 'Fair';
      if (n >= 75 && n <= 89) return 'Good';
      return 'Excellent';
    }

    final re = RegExp(r'\(score:\s*(\d+)\)', caseSensitive: false);
    return text.replaceAllMapped(re, (m) {
      final n = int.tryParse(m.group(1) ?? '');
      if (n == null) return '';
      final label = getScoreDisplayLabel(n);
      return '($label)';
    });
  }

  static String _htmlToPlainText(String raw) {
    var s = raw;
    s = s.replaceAll(
      RegExp(r'<\s*br\s*/?\s*>', caseSensitive: false),
      '\n',
    );
    s = s.replaceAll(
      RegExp(r'</\s*p\s*>', caseSensitive: false),
      '\n',
    );
    s = s.replaceAll(
      RegExp(r'<\s*/?\s*div\s*>', caseSensitive: false),
      '\n',
    );
    s = s.replaceAll(
      RegExp(r'<[^>]*>', dotAll: true),
      '',
    );
    s = s.replaceAll(RegExp(r'[ \t]+'), ' ');
    s = s.replaceAll(RegExp(r'\n{3,}'), '\n\n');
    return s.trim();
  }
}
