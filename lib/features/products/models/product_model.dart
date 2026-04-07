/// Product model for AI Recommended Products.
class ProductModel {
  const ProductModel({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.price,
    this.salePrice,
    this.discount,
    required this.imagePath,
    this.imageUrl,
    required this.treats,
    required this.goals,
    this.majorUsp,
    this.suggestedForWording,
    this.suggestedForConditions,
    this.description,
  });

  final String id;
  final String name;
  final String subtitle;
  /// Net base price in rupees (React: `amount` / `net_price`).
  final int price;

  /// Sale price in rupees (React: `sale_price`). Used only when discounted.
  final int? salePrice;

  /// Discount value. React treats this as either a fraction (0..1), a percent
  /// (1..100), or a currency amount off (>100).
  final double? discount;

  final String imagePath;
  final String? imageUrl;
  final List<String> treats;
  final List<String> goals;

  /// Major USP shown as "Key benefit" in detail screen (React: `major_usp`).
  final String? majorUsp;

  /// Why recommended text (React: `suggested_for_wording`, may include
  /// `(score: N)`).
  final String? suggestedForWording;

  /// Optional extra context (React: `suggested_for_conditions`).
  final List<String>? suggestedForConditions;

  final String? description;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'subtitle': subtitle,
        'price': price,
        'salePrice': salePrice,
        'discount': discount,
        'imagePath': imagePath,
        'imageUrl': imageUrl,
        'treats': treats,
        'goals': goals,
        'majorUsp': majorUsp,
        'suggestedForWording': suggestedForWording,
        'suggestedForConditions': suggestedForConditions,
        'description': description,
      };

  factory ProductModel.fromJson(Map<String, dynamic> json) => ProductModel(
        id: json['id'] as String,
        name: json['name'] as String,
        subtitle: json['subtitle'] as String? ?? '',
        price: _parsePriceToRupees(json['price'] ?? json['amount'] ?? 0),
        salePrice: _parsePriceToRupeesNullable(
          json['salePrice'] ?? json['sale_price'],
        ),
        discount: _parseDoubleNullable(json['discount']),
        imagePath: json['imagePath'] as String,
        imageUrl: json['imageUrl'] as String?,
        treats: List<String>.from((json['treats'] as List?) ?? const []),
        goals: List<String>.from((json['goals'] as List?) ?? const []),
        majorUsp: json['majorUsp'] as String?,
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

  /// Maps backend product payload (`/api/recommend-products`, `/api/get-stored-products`)
  /// into app model while preserving current UI contract.
  factory ProductModel.fromBackendJson(
    Map<String, dynamic> json, {
    required String fallbackId,
  }) {
    final name = (json['name'] ?? 'Product').toString();
    final brand = (json['brand'] ?? '').toString();
    final subtitle = brand.isNotEmpty ? brand : 'Recommended for your skin';
    final netPriceRaw =
        json['amount'] ?? json['net_price'] ?? json['price'] ?? json['mrp'] ?? 0;
    final price = _parsePriceToRupees(netPriceRaw);

    final salePrice = _parsePriceToRupeesNullable(json['sale_price']);
    final discount = _parseDoubleNullable(json['discount']);
    final majorUsp = json['major_usp']?.toString();
    final suggestedForWording = json['suggested_for_wording']?.toString();
    final suggestedForConditions = _toStringList(
      json['suggested_for_conditions'] ?? json['suggestedForConditions'],
    );
    final imageUrl = (json['thumbnail_url'] ??
            json['image_url'] ??
            json['imageUrl'] ??
            '')
        .toString()
        .trim();
    final concerns = <String>{
      ..._toStringList(json['concerns']),
      ..._toStringList(json['detected_conditions']),
      ..._toStringList(json['treats']),
      ..._toStringList(json['targets']),
    }.toList();
    final goals = <String>{
      ..._toStringList(json['goals']),
      ..._toStringList(json['benefits']),
    }.toList();
    return ProductModel(
      id: (json['id'] ?? json['product_id'] ?? fallbackId).toString(),
      name: name,
      subtitle: subtitle,
      price: price,
      imagePath: 'assets/images/product1.png',
      imageUrl: imageUrl.isEmpty ? null : imageUrl,
      treats: concerns,
      goals: goals,
      salePrice: salePrice,
      discount: discount,
      majorUsp: majorUsp,
      suggestedForWording: suggestedForWording,
      suggestedForConditions: suggestedForConditions,
      description: (json['description'] ??
              json['short_description'] ??
              json['about_product'] ??
              majorUsp)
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
    // React stores/prints values like "$12.00" or "₹1,299" or "1299".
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
    // Extract numeric content while keeping decimals.
    final cleaned = s.replaceAll(RegExp(r'[^0-9.\-]'), '');
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  /// Heuristics matching React:
  /// - discount > 0 => discounted
  /// - sale price lower than net => discounted
  bool get hasDiscount {
    final d = discount;
    final sale = salePrice;
    if (d != null && d > 0) return true;
    if (sale != null && sale > 0 && sale < price) return true;
    return false;
  }

  int get unitNetPrice => price;

  int get unitSalePrice {
    final sale = salePrice;
    if (hasDiscount && sale != null && sale > 0) return sale;
    return price;
  }

  String? get majorUspPlainText {
    final raw = majorUsp;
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

  String? get descriptionPlainText {
    final raw = description;
    if (raw == null) return null;
    final plain = _htmlToPlainText(raw);
    return plain.trim().isEmpty ? null : plain.trim();
  }

  /// React: normalize `(score: N)` into `(Critical|Moderate|Fair|Good|Excellent)`.
  String? get whyRecommendedNormalizedText {
    final text = suggestedForWordingPlainText;
    if (text == null || text.isEmpty) return null;
    return normalizeWhyRecommendedText(text);
  }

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

  /// React-like HTML stripping for USP/description text.
  /// - `<br>`/`</p>`/`<div>` become newlines
  /// - other tags are removed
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
    // Compress excessive whitespace while keeping newlines.
    s = s.replaceAll(RegExp(r'[ \t]+'), ' ');
    s = s.replaceAll(RegExp(r'\n{3,}'), '\n\n');
    return s.trim();
  }
}
