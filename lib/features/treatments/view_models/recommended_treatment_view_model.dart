import 'package:nyufaz/features/treatments/models/package_model.dart';
import 'package:nyufaz/features/treatments/models/treatment_model.dart';

/// State for AI Recommended Treatment screen.
class RecommendedTreatmentViewModel {
  RecommendedTreatmentViewModel._();
  static final RecommendedTreatmentViewModel _instance =
      RecommendedTreatmentViewModel._();
  static RecommendedTreatmentViewModel get instance => _instance;

  List<PackageModel> _packages = const [];
  List<TreatmentModel> _treatments = const [];

  List<PackageModel> get packages => List.unmodifiable(_packages);
  List<TreatmentModel> get treatments => List.unmodifiable(_treatments);
  int get totalResultsCount => _packages.length + _treatments.length;

  void setTreatments(List<TreatmentModel> treatments) {
    _treatments = List<TreatmentModel>.from(treatments);
  }
}
