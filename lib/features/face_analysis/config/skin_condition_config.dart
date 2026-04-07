// Display names and UI colors for skin conditions (matches nyufaz-skin frontend).
// With Ollama descriptions enabled, long-form copy comes from the API; otherwise
// use [getStaticConditionDescription] (parity with saloon `skinConditionDescriptions.js`).

import 'package:flutter/material.dart';

const Map<String, String> kConditionDisplayNames = {
  'Wrinkles': 'Fine Lines',
  'Dry skin': 'Dry Skin',
  'Oily skin': 'Oily Skin',
  'Dark circle': 'Under-Eye',
  'Acne': 'Breakouts',
  'Red spot': 'Skin Redness',
  'Pigmentation': 'Pigmentation',
  'Dark spots': 'Dark Spots',
  'Whiteheads': 'White Bumps',
  "Crow's feet": 'Eye Lines',
  'Open Pores': 'Visible Pores',
  'Blackheads': 'Black Bumps',
  'Clogged Pores': 'Pore Buildup',
  'Eye Bags': 'Under-Eye Puffiness',
  'Unknown': 'Other',
  'Mole': 'Skin Spot',
  'Hydration': 'Hydration',
  'Oxygen': 'Oxygen',
  'Smoothness': 'Smoothness',
  'Dullness': 'Dullness',
  'Uneven Skintone': 'Even Tone',
  'Uneven Skin': 'Even Tone',
};

String getConditionDisplayName(String? key) {
  if (key == null || key.isEmpty) return 'Other';
  return kConditionDisplayNames[key] ?? key;
}

/// React saloon [normalizeConditionName] (`skinConditionNormalization.js`).
/// Backend sometimes labels dry-type output as "Dry skin"; the UI merges that
/// with "Oily skin" for scoring and filtering.
String normalizeConditionNameForMatching(String? name) {
  if (name == null || name.isEmpty) return '';
  final t = name.trim();
  if (t.toLowerCase() == 'dry skin') return 'Oily skin';
  return t;
}

/// Static blurbs when `ENABLE_OLLAMA_DESCRIPTIONS` is off (saloon [getConditionDescription]).
const Map<String, String> kStaticConditionDescriptions = {
  'Wrinkles':
      'Fine lines and creases that appear as skin ages, caused by decreased collagen and elastin production.',
  'Dry skin':
      'Skin that lacks moisture, often feeling tight, rough, or flaky. Can be caused by environmental factors or genetics.',
  'Oily skin':
      'Excess sebum production leading to shiny appearance and enlarged pores. Common in T-zone area.',
  'Dark circle':
      'Darkened areas under the eyes caused by thinning skin, blood vessels showing through, or hyperpigmentation.',
  'Acne':
      'Inflammatory skin condition with pimples, blackheads, and cysts. Caused by clogged pores and bacteria.',
  'Red spot':
      'Inflamed or irritated areas on the skin, often indicating sensitivity, irritation, or underlying inflammation.',
  'Pigmentation':
      'Darker patches or spots caused by excess melanin (sun, hormones). Common target of brightening and dark-spot correctors.',
  'Dark spots':
      'Hyperpigmented areas also known as age spots or sun spots. Result from UV exposure and aging.',
  "Crow's feet":
      'Wrinkles that form at the outer corners of the eyes, typically from squinting and natural aging.',
  'Open Pores':
      'Enlarged pores visible on the skin surface, often on nose and cheeks. More prominent in oily skin.',
  'Whiteheads':
      'Closed comedones - small white bumps formed by trapped sebum and dead skin cells in pores.',
  'Blackheads':
      'Open comedones - dark spots caused by oxidized sebum and debris clogging pores.',
  'Clogged Pores':
      'Pores filled with oil, dead skin cells, and debris. Can lead to acne if not properly treated.',
  'Eye Bags':
      'Swollen or puffy areas under the eyes, often caused by fluid retention, allergies, or aging.',
  'Mole':
      'Small, usually harmless growth on the skin. Should be monitored for changes in size, color, or shape.',
  'Unknown':
      'Unidentified skin condition that requires further examination or professional consultation.',
  'Hydration':
      'The level of moisture content in your skin. Well-hydrated skin appears plump, smooth, and radiant. Dehydration can lead to dryness, tightness, and premature aging.',
  'Oxygen':
      'The oxygen saturation level in your skin tissue. Adequate oxygen promotes healthy cell function, collagen production, and gives skin a healthy, rosy glow. Poor oxygenation can result in dull, lifeless skin.',
  'Smoothness':
      'The texture and evenness of your skin surface. Smooth skin has minimal roughness, bumps, or irregularities. Factors affecting smoothness include hydration, exfoliation, and skin care routine.',
  'Dullness':
      'Lack of radiance and brightness in the skin. Dull skin appears lackluster, tired, and may have a grayish or ashy tone. Often caused by dead skin cell buildup, dehydration, or poor circulation.',
  'Uneven Skintone':
      'Irregular distribution of pigmentation across the skin, resulting in patches of different shades. Can be caused by sun exposure, hormonal changes, inflammation, or genetics. Characterized by areas of hyperpigmentation or hypopigmentation.',
};

String getStaticConditionDescription(String conditionName) {
  return kStaticConditionDescriptions[conditionName] ??
      'A skin condition that has been detected. Consult with a dermatologist for professional advice.';
}

/// Returns the backend condition keys that should be allowed when running detection.
///
/// React passes `allowed_conditions` from the UI; when you want "allow all",
/// sending this full list matches the React behavior (no segmentation restriction).
List<String> getAllAllowedConditionKeys() {
  final keys = <String>{
    ...kConditionDisplayNames.keys,
    // Ensure pipeline conditions are always present.
    'Hydration',
    'Oxygen',
    'Smoothness',
    'Dullness',
    'Uneven Skintone',
  };
  // Backend may ignore unknown labels, but avoid sending placeholder keys.
  keys.removeWhere((k) => k.trim().isEmpty || k == 'Unknown');
  final list = keys.toList()..sort();
  return list;
}

/// Colors for radar and concern chips (RGB 0–255). Matches nyufaz-skin CLASS_COLORS_MAP.
const Map<String, int> kConditionColorR = {
  'Wrinkles': 0,
  'Dry skin': 50,
  'Oily skin': 0,
  'Dark circle': 255,
  'Acne': 255,
  'Red spot': 220,
  'Pigmentation': 255,
  'Unknown': 128,
  'Mole': 100,
  'Dark spots': 255,
  'Whiteheads': 148,
  "Crow's feet": 255,
  'Open Pores': 0,
  'Blackheads': 65,
  'Clogged Pores': 160,
  'Eye Bags': 218,
  'Hydration': 0,
  'Oxygen': 100,
  'Smoothness': 218,
  'Dullness': 205,
  'Uneven Skintone': 255,
};
const Map<String, int> kConditionColorG = {
  'Wrinkles': 191,
  'Dry skin': 205,
  'Oily skin': 190,
  'Dark circle': 0,
  'Acne': 0,
  'Red spot': 20,
  'Pigmentation': 69,
  'Unknown': 128,
  'Mole': 100,
  'Dark spots': 105,
  'Whiteheads': 0,
  "Crow's feet": 0,
  'Open Pores': 200,
  'Blackheads': 105,
  'Clogged Pores': 32,
  'Eye Bags': 112,
  'Hydration': 200,
  'Oxygen': 149,
  'Smoothness': 112,
  'Dullness': 133,
  'Uneven Skintone': 99,
};
const Map<String, int> kConditionColorB = {
  'Wrinkles': 255,
  'Dry skin': 50,
  'Oily skin': 255,
  'Dark circle': 255,
  'Acne': 0,
  'Red spot': 60,
  'Pigmentation': 0,
  'Unknown': 128,
  'Mole': 100,
  'Dark spots': 180,
  'Whiteheads': 211,
  "Crow's feet": 255,
  'Open Pores': 200,
  'Blackheads': 225,
  'Clogged Pores': 240,
  'Eye Bags': 214,
  'Hydration': 120,
  'Oxygen': 237,
  'Smoothness': 214,
  'Dullness': 0,
  'Uneven Skintone': 71,
};

int _getChannel(String name, Map<String, int> map) => map[name] ?? 102;

/// Returns Flutter Color for a condition name.
Color getConditionColor(String name) {
  return Color.fromRGBO(
    _getChannel(name, kConditionColorR),
    _getChannel(name, kConditionColorG),
    _getChannel(name, kConditionColorB),
    1,
  );
}

/// Colors by backend class_id (BGR from React -> RGB). Matches nyufaz-skin getColorByClassId.
const Map<int, Color> kColorByClassId = {
  0: Color(0xFF00BFFF), // Wrinkles - cyan
  1: Color(0xFF32CD32), // Dry skin - lime green
  2: Color(0xFF00BEE0), // Oily skin - teal
  3: Color(0xFFFF00FF), // Dark circle - magenta
  4: Color(0xFFFF0000), // Acne - red
  5: Color(0xFFDC143C), // Red spot - crimson
  6: Color(0xFFFF4500), // Pigmentation - red-orange
  7: Color(0xFF808080), // Unknown - gray
  8: Color(0xFF646464), // Mole - dark gray
  9: Color(0xFFFF69B4), // Dark spots - hot pink
  10: Color(0xFF9400D3), // Whiteheads - dark violet
  11: Color(0xFFFF00FF), // Crow's feet - magenta
  12: Color(0xFF00C8C8), // Open Pores - teal
  13: Color(0xFF4169E1), // Blackheads - royal blue
  14: Color(0xFFA020F0), // Clogged Pores - purple
  15: Color(0xFFDA70D6), // Eye Bags - orchid
};

Color getColorByClassId(int classId) {
  return kColorByClassId[classId] ?? const Color(0xFFA020F0);
}

/// Severity bar gradient (dark = poor, light = good). Matches React getConditionGradient.
/// Used when a pipeline condition is selected.
const Map<String, ({Color dark, Color light})> kSeverityGradient = {
  'Oxygen': (
    dark: Color(0xFF8B0000),
    light: Color(0xFFB4DCFF),
  ), // dark blue -> light blue
  'Smoothness': (
    dark: Color(0xFF640064),
    light: Color(0xFFFFC8FF),
  ), // dark purple -> light purple
  'Dullness': (
    dark: Color(0xFF963200),
    light: Color(0xFFFFC800),
  ), // dark amber -> light yellow
  'Uneven Skintone': (
    dark: Color(0xFFC83200),
    light: Color(0xFFFFDCE8),
  ), // dark red-orange -> light peach
  'Hydration': (
    dark: Color(0xFF30123D),
    light: Color(0xFFFFCF27),
  ), // deep purple -> yellow (TURBO-style in React uses multi-stop; this is simplified)
};
