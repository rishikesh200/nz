import 'package:nyufaz/features/products/models/product_model.dart';

/// State for AI Recommended Products screen.
class RecommendedProductsViewModel {
  RecommendedProductsViewModel._();
  static final RecommendedProductsViewModel _instance =
      RecommendedProductsViewModel._();
  static RecommendedProductsViewModel get instance => _instance;

  static const String routineMorning = 'Morning';
  static const String routineEvening = 'Evening';

  int _selectedRoutineIndex = 0; // 0 Morning, 1 Evening
  int get selectedRoutineIndex => _selectedRoutineIndex;
  String get selectedRoutine =>
      _selectedRoutineIndex == 0 ? routineMorning : routineEvening;

  void selectRoutine(int index) {
    _selectedRoutineIndex = index;
  }

  List<ProductModel> _morningProducts = const [];
  List<ProductModel> _eveningProducts = const [];

  List<ProductModel> get products => List.unmodifiable(
      _selectedRoutineIndex == 0 ? _morningProducts : _eveningProducts);
  int get resultsCount => products.length;

  void setProducts({
    required List<ProductModel> morning,
    required List<ProductModel> evening,
  }) {
    _morningProducts = List<ProductModel>.from(morning);
    _eveningProducts = List<ProductModel>.from(evening);
  }
}
