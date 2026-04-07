/// Package = group of treatments for AI Recommended Treatment screen.
class PackageModel {
  const PackageModel({
    required this.id,
    required this.name,
    required this.price,
    required this.treatmentIds,
    this.treats = const [],
    this.goals = const [],
    this.imagePath,
    this.description,
  });

  final String id;
  final String name;
  final int price; // rupees
  /// IDs of treatments included in this package.
  final List<String> treatmentIds;
  /// Skin concerns this package addresses (e.g. 'Tan Removal').
  final List<String> treats;
  /// Skin goals this package supports (e.g. 'Glow Boost').
  final List<String> goals;
  final String? imagePath;
  final String? description;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'price': price,
        'treatmentIds': treatmentIds,
        'treats': treats,
        'goals': goals,
        'imagePath': imagePath,
        'description': description,
      };

  factory PackageModel.fromJson(Map<String, dynamic> json) => PackageModel(
        id: json['id'] as String,
        name: json['name'] as String,
        price: json['price'] as int,
        treatmentIds: List<String>.from(json['treatmentIds'] as List),
        treats: json['treats'] != null
            ? List<String>.from(json['treats'] as List)
            : const [],
        goals: json['goals'] != null
            ? List<String>.from(json['goals'] as List)
            : const [],
        imagePath: json['imagePath'] as String?,
        description: json['description'] as String?,
      );
}
