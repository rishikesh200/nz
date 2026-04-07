import 'package:flutter/foundation.dart';

/// `page-setup` response.
class SessionPageSetup {
  const SessionPageSetup({required this.externalFields});

  /// Backend returns `external_fields` as a free-form JSON object.
  final Map<String, dynamic> externalFields;

  String? get orgLogoUrl {
    final v = externalFields['org_logo'];
    return v is String && v.trim().isNotEmpty ? v.trim() : null;
  }

  String? get plan {
    final v = externalFields['plan'];
    return v is String && v.trim().isNotEmpty ? v.trim() : null;
  }

  factory SessionPageSetup.fromJson(Map<String, dynamic> json) {
    final data = _unwrapData(json);
    dynamic extRaw = data['external_fields'] ?? json['external_fields'];
    if (extRaw == null && json['data'] is List) {
      final list = json['data'] as List;
      if (list.isNotEmpty && list.first is Map) {
        final first = Map<String, dynamic>.from(list.first as Map);
        extRaw = first['external_fields'];
      }
    }
    final ext = extRaw is Map ? Map<String, dynamic>.from(extRaw) : <String, dynamic>{};
    return SessionPageSetup(externalFields: ext);
  }
}

/// `landing-page` response.
class SessionLandingPage {
  const SessionLandingPage({
    required this.thumbnailUrl,
    required this.description,
    required this.ctaPosition,
    this.ctaText = '',
    this.ctaPrimaryColor = '',
    this.ctaSecondaryColor = '',
    this.ctaTextColor = '',
    this.ctaBackgroundType = '',
  });

  final String thumbnailUrl;
  final String description;
  final String ctaPosition; // 'top' | 'bottom' | ''

  /// Saloon `LandingPage.jsx`: `cta_text` (default in UI: "Start Skin Analysis").
  final String ctaText;

  /// From `button.primary_color` / `button.secondary_color` / `button.text_color`, or `cta_color` for text.
  final String ctaPrimaryColor;
  final String ctaSecondaryColor;
  final String ctaTextColor;

  /// From `button.background_type` (`gradient` / `solid`).
  final String ctaBackgroundType;

  /// Orb fill: saloon landing + `SaloonStartCanvasButton` (gradient needs two hex colors).
  bool get orbUsesGradient =>
      ctaBackgroundType.toLowerCase().trim() == 'gradient' &&
      ctaPrimaryColor.trim().isNotEmpty &&
      ctaSecondaryColor.trim().isNotEmpty;

  bool get hasThumbnail => thumbnailUrl.trim().isNotEmpty;
  bool get hasDescription => description.trim().isNotEmpty;

  /// Two-line label for [AnimatedStartButton] when API omits text (legacy app behavior).
  static const String defaultCtaLabel = 'Start \n Analysis';

  String get effectiveCtaLabel {
    final t = ctaText.trim();
    if (t.isEmpty) return defaultCtaLabel;
    return t;
  }

  factory SessionLandingPage.fromJson(Map<String, dynamic> json) {
    final data = _unwrapData(json);

    String? thumbnail;
    String? description;
    String? ctaPosition;
    String? ctaText;
    String? ctaPrimary;
    String? ctaSecondary;
    String? ctaTextColor;
    String? ctaBgType;

    // React reads: data.thumbnail / data.description / data.cta_position
    final t = data['thumbnail'];
    final d = data['description'];
    final p = data['cta_position'];
    if (t is String) thumbnail = t;
    if (d is String) description = d;
    if (p is String) ctaPosition = p;

    final ct = data['cta_text'];
    if (ct is String) ctaText = ct;

    final remoteCtaColor = data['cta_color'];
    if (remoteCtaColor is String) ctaTextColor = remoteCtaColor;

    final remoteButton = data['button'];
    if (remoteButton is Map) {
      final b = Map<String, dynamic>.from(remoteButton);
      final pc = b['primary_color'];
      final sc = b['secondary_color'];
      final tx = b['text_color'];
      final bt = b['background_type'];
      if (pc is String) ctaPrimary = pc;
      if (sc is String) ctaSecondary = sc;
      if (tx is String) ctaTextColor = tx;
      if (bt is String) ctaBgType = bt;
    }

    // Sometimes backend may return array-ish payloads; accept minimal.
    if (thumbnail == null || description == null || ctaPosition == null) {
      final raw = json['data'];
      if (raw is List && raw.isNotEmpty && raw.first is Map) {
        final first = Map<String, dynamic>.from(raw.first as Map);
        thumbnail ??= (first['thumbnail'] is String) ? first['thumbnail'] as String : null;
        description ??= (first['description'] is String) ? first['description'] as String : null;
        ctaPosition ??= (first['cta_position'] is String) ? first['cta_position'] as String : null;
        ctaText ??= (first['cta_text'] is String) ? first['cta_text'] as String : null;
        final fb = first['button'];
        if (fb is Map) {
          final b = Map<String, dynamic>.from(fb);
          final pc = b['primary_color'];
          final sc = b['secondary_color'];
          final tx = b['text_color'];
          final bt = b['background_type'];
          if (pc is String) ctaPrimary ??= pc;
          if (sc is String) ctaSecondary ??= sc;
          if (tx is String) ctaTextColor ??= tx;
          if (bt is String) ctaBgType ??= bt;
        }
        final fc = first['cta_color'];
        if (fc is String) ctaTextColor ??= fc;
      }
    }

    final effectivePos =
        (ctaPosition == 'top' || ctaPosition == 'bottom') ? ctaPosition! : '';

    String trimColor(String? s) => (s is String) ? s.trim() : '';

    return SessionLandingPage(
      thumbnailUrl: (thumbnail ?? '').trim(),
      description: (description ?? '').trim(),
      ctaPosition: effectivePos,
      ctaText: (ctaText ?? '').trim(),
      ctaPrimaryColor: trimColor(ctaPrimary),
      ctaSecondaryColor: trimColor(ctaSecondary),
      ctaTextColor: trimColor(ctaTextColor),
      ctaBackgroundType: (ctaBgType ?? '').trim().toLowerCase(),
    );
  }
}

/// `questionnaire` response: a list of dynamic questions.
///
/// Supports `yes_no` (chip list), `number` (numeric constraint, e.g. min age),
/// `contact` (map of field → visible), and legacy list-only `options`.
class SessionQuestionnaireQuestion {
  const SessionQuestionnaireQuestion({
    required this.label,
    required this.keyValue,
    required this.required,
    required this.chipOptions,
    this.order = 0,
    this.questionType = '',
    this.numberMin,
    this.contactFields = const {},
  });

  final String label;

  /// Backend uses `key` with values "yes"/"no" for gating.
  final String keyValue;
  final bool required;

  /// Choice options for `yes_no` / chip-style questions.
  final List<String> chipOptions;

  /// Sort order from API (`order`).
  final int order;

  /// Lowercase API `type`: `yes_no`, `number`, `contact`, …
  final String questionType;

  /// When `type` is `number` and `options` is a number (e.g. min age `18`).
  final int? numberMin;

  /// When `type` is `contact`: which fields to show (`name`, `phone`, `email` keys).
  final Map<String, bool> contactFields;

  /// Segmentation-style hide flag.
  bool get isHidden => keyValue.toLowerCase().trim() == 'no';

  bool get isContact => questionType == 'contact';

  bool get isNumber => questionType == 'number';

  /// Saloon `UserInfoPage.jsx`: `yes_no`, `multi-select`, `single-select`, `select`
  /// use the same option/chip UX; legacy rows may omit `type` but send a string list in `options`.
  bool get isYesNo =>
      questionType == 'yes_no' ||
      questionType == 'multi-select' ||
      questionType == 'single-select' ||
      questionType == 'select' ||
      (questionType.isEmpty && chipOptions.isNotEmpty && !isContact);

  /// Select-like types that fall back to a free-text field when `options` is empty (React parity).
  bool get isSelectLikeEmptyOptionsText =>
      questionType == 'yes_no' ||
      questionType == 'multi-select' ||
      questionType == 'single-select' ||
      questionType == 'select';

  /// `contact` visibility — keys normalized to lowercase.
  bool get contactShowsName => contactFields['name'] == true;
  bool get contactShowsPhone => contactFields['phone'] == true;
  bool get contactShowsEmail => contactFields['email'] == true;

  factory SessionQuestionnaireQuestion.fromJson(Map<String, dynamic> json) {
    final label = (json['label'] is String) ? (json['label'] as String).trim() : '';
    final keyValue = (json['key'] is String) ? (json['key'] as String).trim() : '';
    // React: `q.required !== false` — omit or null counts as required.
    final required = json['required'] != false;
    final orderRaw = json['order'];
    final order = orderRaw is int
        ? orderRaw
        : (orderRaw is num ? orderRaw.toInt() : 0);

    final typeRaw = json['type'];
    final questionType = (typeRaw is String) ? typeRaw.trim().toLowerCase() : '';

    final optsRaw = json['options'];
    final chipOptions = <String>[];
    int? numberMin;
    final contactFields = <String, bool>{};

    if (optsRaw is List) {
      for (final o in optsRaw) {
        if (o == null) continue;
        final s = (o is String) ? o.trim() : o.toString().trim();
        if (s.isNotEmpty) chipOptions.add(s);
      }
    } else if (optsRaw is num) {
      numberMin = optsRaw.round();
    } else if (optsRaw is Map) {
      for (final e in optsRaw.entries) {
        final k = e.key.toString().trim();
        if (k.isEmpty) continue;
        final nk = _normalizeContactKey(k);
        if (nk == null) continue;
        final v = e.value;
        contactFields[nk] = v == true || v == 'true' || v == 1;
      }
    }

    return SessionQuestionnaireQuestion(
      label: label,
      keyValue: keyValue,
      required: required,
      chipOptions: chipOptions,
      order: order,
      questionType: questionType,
      numberMin: numberMin,
      contactFields: contactFields,
    );
  }

  static String? _normalizeContactKey(String k) {
    final lower = k.toLowerCase();
    if (lower == 'name') return 'name';
    if (lower == 'phone' || lower == 'mobile' || lower == 'mobilenumber') {
      return 'phone';
    }
    if (lower == 'email') return 'email';
    return null;
  }

  static List<SessionQuestionnaireQuestion> sortedVisible(
    List<SessionQuestionnaireQuestion> raw,
  ) {
    final list = raw.where((q) => !q.isHidden).toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    return list;
  }

  /// Legacy alias for chip lists.
  List<String> get options => chipOptions;

  static List<SessionQuestionnaireQuestion>? listFromJson(
    Map<String, dynamic> json,
  ) {
    final data = _unwrapData(json);
    // React: `data?.questions ?? data?.data?.questions ?? (Array.isArray(data) ? data : [])`
    dynamic list = data['fields'] ?? data['questions'];
    if (list == null) {
      final nested = data['data'];
      if (nested is Map) {
        final nm = Map<String, dynamic>.from(nested);
        list = nm['questions'] ?? nm['fields'] ?? nm['data'];
      } else if (nested is List) {
        list = nested;
      }
    }
    if (list == null) list = data['data'];
    if (list is! List) return null;
    final out = <SessionQuestionnaireQuestion>[];
    for (final item in list) {
      if (item is Map) {
        out.add(SessionQuestionnaireQuestion.fromJson(Map<String, dynamic>.from(item)));
      }
    }
    return out;
  }
}

/// `segmentation` response: list of fields with key yes/no and options list.
class SessionSegmentation {
  const SessionSegmentation({required this.fields});

  final List<SessionSegmentationField> fields;

  /// Ported from React `normalizeSegmentationOption()` so option text from the
  /// admin panel maps to the exact condition keys used in results.
  ///
  /// Also normalizes typographic apostrophes (e.g. JSON `\u2019` in "Crow's feet")
  /// and common casing drift ("Eye bags" → [kConditionDisplayNames] key `Eye Bags`).
  static String? normalizeSegmentationOption(String? option) {
    final raw = option?.trim();
    if (raw == null || raw.isEmpty) return null;
    final s = raw
        .replaceAll('\u2019', "'")
        .replaceAll('\u2018', "'")
        .replaceAll('\u2032', "'");
    final lower = s.toLowerCase();
    if (lower.startsWith('uneven') ||
        lower.contains('uneven skin') ||
        lower.contains('uneven tone')) {
      return 'Uneven Skintone';
    }
    if (lower.startsWith('hydration')) return 'Hydration';
    if (lower.contains('smoothness')) return 'Smoothness';
    if (lower.startsWith('oxygen')) return 'Oxygen';
    if (lower.startsWith('dullness')) return 'Dullness';
    if (s == 'Wrinkles') return 'Wrinkles';
    if (s == 'Dry skin') return 'Dry skin';
    if (s == 'Oily skin') return 'Oily skin';
    if (s == 'Dark circle') return 'Dark circle';
    if (s == 'Acne') return 'Acne';
    if (s == 'Red spot') return 'Red spot';
    if (s == 'Pigmentation') return 'Pigmentation';
    if (s == 'Mole') return 'Mole';
    if (s == 'Dark spots') return 'Dark spots';
    if (s == 'Whiteheads') return 'Whiteheads';
    if (s == "Crow's feet") return "Crow's feet";
    if (s == 'Open pores') return 'Open Pores';
    if (s == 'Blackheads') return 'Blackheads';
    if (s == 'Clogged pores') return 'Clogged Pores';
    if (s == 'Eye Bags' || lower == 'eye bags') return 'Eye Bags';
    if (s == 'Unknown') return 'Unknown';
    return s;
  }

  /// React behavior: allowed conditions are union of options for fields where key=="yes".
  Set<String> get allowedOptions {
    final out = <String>{};
    for (final f in fields) {
      if (f.keyValue != 'yes') continue;
      for (final opt in f.options) {
        final normalized = normalizeSegmentationOption(opt);
        if (normalized != null && normalized.trim().isNotEmpty) {
          out.add(normalized.trim());
        }
      }
    }
    return out;
  }

  /// Saloon [SkinResultsPage.jsx]: when a row labeled `Advanced graphical charts`
  /// exists, `showRadarChart` is set to `key === 'yes'` (replacing the plan default).
  /// If that label is absent, some backends send `Radar Chart` instead — same rule.
  /// Returns `null` when neither row exists → use [SkinAnalysisPlanFlags.enableRadarChart].
  bool? get radarChartEnabledFromSegmentation {
    for (final f in fields) {
      if (f.label == 'Advanced graphical charts') {
        return f.keyValue.toLowerCase() == 'yes';
      }
    }
    for (final f in fields) {
      if (f.label == 'Radar Chart') {
        return f.keyValue.toLowerCase() == 'yes';
      }
    }
    return null;
  }

  factory SessionSegmentation.fromJson(Map<String, dynamic> json) {
    final data = _unwrapData(json);
    // React: `data?.fields ?? data?.data?.fields`
    dynamic raw = data['fields'] ?? data['questions'];
    if (raw == null && data['data'] is Map) {
      final inner = Map<String, dynamic>.from(data['data'] as Map);
      raw = inner['fields'] ?? inner['questions'] ?? inner['data'];
    }
    if (raw == null && data['data'] is List) {
      raw = data['data'];
    }
    if (raw == null) raw = data['data'];
    final list = raw is List ? raw : null;
    if (list == null) return const SessionSegmentation(fields: []);
    final out = <SessionSegmentationField>[];
    for (final item in list) {
      if (item is Map) out.add(SessionSegmentationField.fromJson(Map<String, dynamic>.from(item)));
    }
    return SessionSegmentation(fields: out);
  }
}

class SessionSegmentationField {
  const SessionSegmentationField({
    required this.keyValue,
    required this.options,
    this.label = '',
  });

  final String label;
  final String keyValue; // yes/no
  final List<String> options;

  factory SessionSegmentationField.fromJson(Map<String, dynamic> json) {
    final label = (json['label'] is String) ? (json['label'] as String).trim() : '';
    final k = json['key'];
    String keyValue = '';
    if (k is String) {
      keyValue = k.trim();
    } else if (k == true) {
      keyValue = 'yes';
    } else if (k == false) {
      keyValue = 'no';
    }
    final optsRaw = json['options'];
    final options = <String>[];
    if (optsRaw is List) {
      for (final o in optsRaw) {
        if (o == null) continue;
        final s = (o is String) ? o.trim() : o.toString().trim();
        if (s.isNotEmpty) options.add(s);
      }
    }
    return SessionSegmentationField(
      keyValue: keyValue,
      options: options,
      label: label,
    );
  }
}

/// `skin-goal` response: config that controls whether goals step is shown.
///
/// Saloon [SkinGoalsPage.jsx]: `selected_fields`, hero image `skin_goal_image` or `image`.
class SessionSkinGoalConfig {
  const SessionSkinGoalConfig({
    required this.selectedFields,
    this.imageUrl = '',
  });

  final List<String> selectedFields;

  /// Public URL from `skin_goal_image` (preferred) or `image` (React order).
  final String imageUrl;

  bool get isEmpty => selectedFields.isEmpty;

  factory SessionSkinGoalConfig.fromJson(Map<String, dynamic> json) {
    final data = _unwrapData(json);

    List<String> parseFields(Map<String, dynamic> m) {
      final raw = m['selected_fields'] ?? m['selectedFields'] ?? m['fields'];
      final out = <String>[];
      if (raw is List) {
        for (final v in raw) {
          if (v == null) continue;
          final s = (v is String) ? v.trim() : v.toString().trim();
          if (s.isNotEmpty) out.add(s);
        }
      }
      return out;
    }

    String? parseImageUrl(Map<String, dynamic> m) {
      for (final k in ['skin_goal_image', 'image']) {
        final v = m[k];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
      return null;
    }

    var fields = parseFields(data);
    var imageUrl = parseImageUrl(data);
    if (fields.isEmpty && data['data'] is Map) {
      final inner = Map<String, dynamic>.from(data['data'] as Map);
      fields = parseFields(inner);
      imageUrl ??= parseImageUrl(inner);
    }

    return SessionSkinGoalConfig(
      selectedFields: fields,
      imageUrl: imageUrl ?? '',
    );
  }
}

/// Session app-data `GET .../summary` — saloon [SkinRoutinePage] parity.
class SessionSummaryAppData {
  const SessionSummaryAppData({
    this.aiGeneratedSummaryRaw,
    this.aiGeneratedRoutineRaw,
    this.downloadPdfTemplateRaw,
    this.emailDeliveryRaw,
    this.fetchSucceeded = true,
  });

  /// Lowercase `'yes'` / `'no'` when API sent a value; otherwise null.
  final String? aiGeneratedSummaryRaw;
  final String? aiGeneratedRoutineRaw;
  final String? downloadPdfTemplateRaw;
  final String? emailDeliveryRaw;

  /// When false (network / non-200), routine still runs with lenient defaults.
  final bool fetchSucceeded;

  /// No org token: same visibility defaults as saloon before any fetch.
  static const SessionSummaryAppData withoutAppSessionToken =
      SessionSummaryAppData();

  factory SessionSummaryAppData.fromJson(Map<String, dynamic> json) {
    final data = _unwrapData(json);
    final ai = data['ai_generated_summary'];
    final rout = data['ai_generated_routine'];
    final pdf = data['download_pdf_template'];
    final email = data['email_delivery'];
    String? normAi;
    if (ai is String) {
      final t = ai.trim().toLowerCase();
      if (t == 'yes' || t == 'no') normAi = t;
    }
    String? normRout;
    if (rout is String) {
      final t = rout.trim().toLowerCase();
      if (t == 'yes' || t == 'no') normRout = t;
    }
    String? normPdf;
    if (pdf is String) {
      final t = pdf.trim().toLowerCase();
      if (t == 'yes' || t == 'no') normPdf = t;
    }
    String? normEmail;
    if (email is String) {
      final t = email.trim().toLowerCase();
      if (t == 'yes' || t == 'no') normEmail = t;
    }
    return SessionSummaryAppData(
      aiGeneratedSummaryRaw: normAi,
      aiGeneratedRoutineRaw: normRout,
      downloadPdfTemplateRaw: normPdf,
      emailDeliveryRaw: normEmail,
      fetchSucceeded: true,
    );
  }

  /// Saloon: hide AI Summary block only when `ai_generated_summary === 'no'`.
  bool get showAiSummaryTab => aiGeneratedSummaryRaw != 'no';

  /// Saloon: hide AI Routine block only when `ai_generated_routine === 'no'`.
  bool get showAiRoutineTab => aiGeneratedRoutineRaw != 'no';

  /// Saloon: show PDF action only when `download_pdf_template === 'yes'`.
  bool get showPdfButton => downloadPdfTemplateRaw == 'yes';

  /// Saloon: show Email action only when `email_delivery === 'yes'`.
  bool get showEmailButton => emailDeliveryRaw == 'yes';

  /// Saloon body: `ai_generated_summary: token ? (state === 'yes') : true`.
  /// On fetch failure send true so the screen does not stall.
  bool aiGeneratedSummaryForRoutineBody(bool hasAppSessionToken) {
    if (!hasAppSessionToken) return true;
    if (!fetchSucceeded) return true;
    return aiGeneratedSummaryRaw == 'yes';
  }
}

/// `GET .../capture` — content for the “Privacy and Consent” notice shown
/// before starting a scan (React parity).
class SessionCaptureAppData {
  const SessionCaptureAppData({required this.textArea});

  final String textArea;

  bool get hasText => textArea.trim().isNotEmpty;

  /// Backend content can contain basic HTML; render as readable plain text.
  String get textAreaPlainText => _htmlToPlainText(textArea);

  factory SessionCaptureAppData.fromJson(Map<String, dynamic> json) {
    final data = _unwrapData(json);
    final raw = data['text_area'] ?? data['textArea'];
    final text = (raw is String) ? raw.trim() : '';
    return SessionCaptureAppData(textArea: text);
  }
}

/// `GET .../suggest-product` config.
/// Used to cap recommendation count and scope recommendations by org.
///
/// Saloon product / treatment / routine pages: `product_suggestion` / `service_suggestion`
/// strict `'yes'`,
/// `morning_count` / `evening_count` for per-slot product caps when
/// `product_suggest_limit` is null.
class SessionSuggestProductConfig {
  const SessionSuggestProductConfig({
    this.productSuggestLimit,
    this.treatmentSuggestLimit,
    this.organizationId,
    this.morningCount,
    this.eveningCount,
    this.productRecommendationsEnabled = true,
    this.treatmentRecommendationsEnabled = true,
  });

  final int? productSuggestLimit;
  final int? treatmentSuggestLimit;
  final String? organizationId;

  /// From `morning_count` when positive; else null.
  final int? morningCount;

  /// From `evening_count` when positive; else null.
  final int? eveningCount;

  /// Saloon product page: only when `product_suggestion === 'yes'`.
  final bool productRecommendationsEnabled;

  /// Saloon treatment page: only when `service_suggestion === 'yes'`.
  final bool treatmentRecommendationsEnabled;

  static int? _parseInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is double) return v.toInt();
    if (v is String) {
      final t = v.trim();
      if (t.isEmpty) return null;
      return int.tryParse(t);
    }
    return null;
  }

  static String? _parseString(dynamic v) {
    if (v is String) {
      final t = v.trim();
      return t.isEmpty ? null : t;
    }
    return null;
  }

  /// Caps for each routine column (React: per-slot counts fall back to global limit
  /// then [defaultSlotLimit]).
  int morningProductSlotLimit({int defaultSlotLimit = 4}) {
    if (morningCount != null && morningCount! > 0) return morningCount!;
    if (productSuggestLimit != null && productSuggestLimit! >= 1) {
      return productSuggestLimit!;
    }
    return defaultSlotLimit;
  }

  int eveningProductSlotLimit({int defaultSlotLimit = 4}) {
    if (eveningCount != null && eveningCount! > 0) return eveningCount!;
    if (productSuggestLimit != null && productSuggestLimit! >= 1) {
      return productSuggestLimit!;
    }
    return defaultSlotLimit;
  }

  /// React treatment page uses `product_suggest_limit` when valid, else default 8.
  int effectiveTreatmentSuggestLimit({int fallback = 8}) {
    if (treatmentSuggestLimit != null && treatmentSuggestLimit! >= 1) {
      return treatmentSuggestLimit!;
    }
    if (productSuggestLimit != null && productSuggestLimit! >= 1) {
      return productSuggestLimit!;
    }
    return fallback;
  }

  factory SessionSuggestProductConfig.fromJson(Map<String, dynamic> json) {
    final data = _unwrapData(json);

    final productLimit =
        _parseInt(data['product_suggest_limit'] ?? data['productSuggestLimit']);
    final treatmentLimit =
        _parseInt(data['treatment_suggest_limit'] ?? data['treatmentSuggestLimit']);
    final orgId =
        _parseString(data['organization_id'] ?? data['organizationId']);

    final mc = _parseInt(data['morning_count'] ?? data['morningCount']);
    final ec = _parseInt(data['evening_count'] ?? data['eveningCount']);
    final morning = (mc != null && mc > 0) ? mc : null;
    final evening = (ec != null && ec > 0) ? ec : null;

    final prodRaw = data['product_suggestion'] ?? data['product'];
    final productEnabled =
        prodRaw is String && prodRaw.trim().toLowerCase() == 'yes';

    final svcRaw = data['service_suggestion'] ?? data['treatment'];
    final treatmentEnabled =
        svcRaw is String && svcRaw.trim().toLowerCase() == 'yes';

    return SessionSuggestProductConfig(
      productSuggestLimit: productLimit,
      treatmentSuggestLimit: treatmentLimit,
      organizationId: orgId,
      morningCount: morning,
      eveningCount: evening,
      productRecommendationsEnabled: productEnabled,
      treatmentRecommendationsEnabled: treatmentEnabled,
    );
  }
}

String _htmlToPlainText(String input) {
  return input
      .replaceAll(RegExp(r'<\s*br\s*/?\s*>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]*>', dotAll: true), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .trim();
}

Map<String, dynamic> _unwrapData(Map<String, dynamic> json) {
  final d = json['data'];
  if (d is Map) return Map<String, dynamic>.from(d);
  return json;
}

void debugPrintAppDataPreview(String label, Map<String, dynamic> json) {
  if (!kDebugMode) return;
  debugPrint('[AppData] $label keys=${json.keys.toList()}');
}

