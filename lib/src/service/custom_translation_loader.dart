// lib/src/service/custom_translation_loader.dart
import 'dart:convert';
import 'dart:ui';

import 'package:easy_localization/easy_localization.dart' show AssetLoader;
import 'package:flutter/services.dart';

/// Robust loader:
/// - Looks for locale files in BOTH:
///     1) lib/translations (default/base)
///     2) assets/translations (your overrides)
/// - Tries: xx-YY.json → xx_YY.json → xx.json → en.json
/// - Merges: default ⟶ user (user wins)
/// - Always returns a non-null map (empty if nothing found)
class CustomTranslationLoader extends AssetLoader {
  const CustomTranslationLoader();

  // In-memory cache so we don't read the same asset multiple times.
  static final Map<String, Map<String, dynamic>> _cache = {};

  @override
  Future<Map<String, dynamic>> load(String _, Locale locale) async {
    final lang = locale.languageCode; // e.g. "en"
    final country = locale.countryCode; // e.g. "US"
    final tagDash = country == null ? lang : '$lang-$country'; // "en-US"
    final tagUndr = country == null ? lang : '${lang}_$country'; // "en_US"

    // 1) Base/default translations (if you keep any there)
    final defaultCandidates = <String>[
      'lib/translations/$tagDash.json',
      'lib/translations/$tagUndr.json',
      'lib/translations/$lang.json',
      'lib/translations/en.json',
    ];

    // 2) User overrides in assets/translations (primary source)
    final userCandidates = <String>[
      'assets/translations/$tagDash.json',
      'assets/translations/$tagUndr.json',
      'assets/translations/$lang.json',
      'assets/translations/en.json',
    ];

    Map<String, dynamic> merged = {};

    // Load defaults first
    for (final p in defaultCandidates) {
      final m = await _readJson(p);
      if (m != null) merged = _merge(merged, m);
    }

    // Then user overrides (win)
    for (final p in userCandidates) {
      final m = await _readJson(p);
      if (m != null) merged = _merge(merged, m);
    }

    return merged; // never null
  }

  Future<Map<String, dynamic>?> _readJson(String assetPath) async {
    if (_cache.containsKey(assetPath)) return _cache[assetPath];
    try {
      final s = await rootBundle.loadString(assetPath);
      final Map<String, dynamic> m = json.decode(s) as Map<String, dynamic>;
      _cache[assetPath] = m;
      return m;
    } catch (_) {
      return null; // not found or invalid – ignore silently
    }
  }

  Map<String, dynamic> _merge(
    Map<String, dynamic> base,
    Map<String, dynamic> override,
  ) {
    final out = Map<String, dynamic>.from(base);
    override.forEach((k, v) {
      if (v is Map && out[k] is Map) {
        out[k] = _merge(
          out[k] as Map<String, dynamic>,
          v as Map<String, dynamic>,
        );
      } else {
        out[k] = v;
      }
    });
    return out;
  }
}
