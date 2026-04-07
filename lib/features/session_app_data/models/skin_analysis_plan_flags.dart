class SkinAnalysisPlanFlags {
  const SkinAnalysisPlanFlags({
    required this.enableRadarChart,
    required this.enableBeforeRadarChart,
    required this.enableSideCapture,
    required this.enableOllamaDescriptions,
    required this.enableOllamaSummary,
    required this.enableOllamaRoutine,
  });

  final bool enableRadarChart;
  final bool enableBeforeRadarChart;
  final bool enableSideCapture;
  final bool enableOllamaDescriptions;
  final bool enableOllamaSummary;
  final bool enableOllamaRoutine;

  static SkinAnalysisPlanFlags fromPlan(String? plan) {
    final p = (plan ?? '').trim().toLowerCase();
    final valid = (p == 'standard' || p == 'growth' || p == 'pro') ? p : null;

    final enableRadarChart = valid == 'growth' || valid == 'pro';
    final enableBeforeRadarChart = valid == 'pro';
    // React parity: missing/invalid plan => enable side capture.
    final enableSideCapture = valid == 'growth' || valid == 'pro' || valid == null;

    final enableOllamaDescriptions = valid == 'growth' || valid == 'pro';
    final enableOllamaSummary = valid == 'growth' || valid == 'pro';
    final enableOllamaRoutine = valid == 'growth' || valid == 'pro';

    return SkinAnalysisPlanFlags(
      enableRadarChart: enableRadarChart,
      enableBeforeRadarChart: enableBeforeRadarChart,
      enableSideCapture: enableSideCapture,
      enableOllamaDescriptions: enableOllamaDescriptions,
      enableOllamaSummary: enableOllamaSummary,
      enableOllamaRoutine: enableOllamaRoutine,
    );
  }
}

