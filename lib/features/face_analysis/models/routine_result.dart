/// AI routine step (morning/evening item from generate-routine).
class RoutineStep {
  const RoutineStep({
    required this.step,
    this.product,
  });

  final String step;
  final String? product;

  factory RoutineStep.fromJson(Map<String, dynamic> json) {
    return RoutineStep(
      step: (json['step'] ?? json['text'] ?? '') as String,
      product: json['product'] as String?,
    );
  }
}

/// Response from POST /api/generate-routine.
class RoutineResult {
  const RoutineResult({
    required this.success,
    this.summary = '',
    this.morning = const [],
    this.evening = const [],
    this.skinAge,
  });

  final bool success;
  final String summary;
  final List<RoutineStep> morning;
  final List<RoutineStep> evening;
  final num? skinAge;

  factory RoutineResult.fromJson(Map<String, dynamic> json) {
    final routine = json['routine'] as Map<String, dynamic>? ?? {};
    final morningList = routine['morning'] as List<dynamic>? ?? [];
    final eveningList = routine['evening'] as List<dynamic>? ?? [];
    // Backend returns morning/evening as List<String> (step text) or List<Map> with 'step' key.
    List<RoutineStep> toSteps(List<dynamic> list) {
      return list.map((e) {
        if (e is String) return RoutineStep(step: e, product: null);
        if (e is Map<String, dynamic>) return RoutineStep.fromJson(e);
        return const RoutineStep(step: '', product: null);
      }).toList();
    }
    num? skinAgeVal;
    final skinAgeObj = json['skin_age'];
    if (skinAgeObj is num) {
      skinAgeVal = skinAgeObj;
    } else if (skinAgeObj is Map<String, dynamic> && skinAgeObj['skin_age'] != null) {
      skinAgeVal = (skinAgeObj['skin_age'] as num);
    }
    return RoutineResult(
      success: json['success'] == true,
      summary: (json['summary'] ?? '') as String,
      morning: toSteps(morningList),
      evening: toSteps(eveningList),
      skinAge: skinAgeVal,
    );
  }
}
