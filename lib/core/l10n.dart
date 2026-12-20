import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

class AppLanguage {
  const AppLanguage(this.code, this.country, this.name, this.flag);
  final String code;
  final String country;
  final String name;
  final String flag;

  Locale get locale => Locale(code, country);
}

const List<AppLanguage> kLanguages = [
  AppLanguage('en', 'US', 'English', '🇺🇸'),
  AppLanguage('hi', 'IN', 'हिन्दी', '🇮🇳'),
  AppLanguage('gu', 'IN', 'ગુજરાતી', '🇮🇳'),
  AppLanguage('ar', 'SA', 'العربية', '🇸🇦'),
  AppLanguage('de', 'DE', 'Deutsch', '🇩🇪'),
  AppLanguage('es', 'ES', 'Español', '🇪🇸'),
  AppLanguage('fr', 'FR', 'Français', '🇫🇷'),
  AppLanguage('pt', 'PT', 'Português', '🇵🇹'),
  AppLanguage('ru', 'RU', 'Русский', '🇷🇺'),
  AppLanguage('tr', 'TR', 'Türkçe', '🇹🇷'),
  AppLanguage('ja', 'JP', '日本語', '🇯🇵'),
  AppLanguage('ko', 'KR', '한국어', '🇰🇷'),
  AppLanguage('zh', 'CN', '中文', '🇨🇳'),
  AppLanguage('vi', 'VN', 'Tiếng Việt', '🇻🇳'),
  AppLanguage('ne', 'NP', 'नेपाली', '🇳🇵'),
];

/// JSON-backed translations with English fallback, so a key missing in one
/// language never shows up blank.
class L10n {
  L10n(this.locale, this._strings, this._fallback);

  final Locale locale;
  final Map<String, String> _strings;
  final Map<String, String> _fallback;

  static L10n of(BuildContext context) =>
      Localizations.of<L10n>(context, L10n)!;

  static const LocalizationsDelegate<L10n> delegate = _L10nDelegate();

  static String? _nonEmpty(String? s) => (s == null || s.isEmpty) ? null : s;

  String tr(String key, [Map<String, Object>? args]) {
    // Empty values count as untranslated (ar.json ships placeholders).
    var s = _nonEmpty(_strings[key]) ?? _nonEmpty(_fallback[key]) ?? key;
    if (args != null) {
      args.forEach((k, v) => s = s.replaceAll('{$k}', '$v'));
    }
    return s;
  }

  bool has(String key) =>
      _strings.containsKey(key) || _fallback.containsKey(key);
}

class _L10nDelegate extends LocalizationsDelegate<L10n> {
  const _L10nDelegate();

  static final Map<String, Map<String, String>> _cache = {};

  @override
  bool isSupported(Locale locale) =>
      kLanguages.any((l) => l.code == locale.languageCode);

  static Future<Map<String, String>> _load(String code) async {
    final cached = _cache[code];
    if (cached != null) return cached;
    try {
      final raw = await rootBundle.loadString('assets/lang/$code.json');
      final map = (json.decode(raw) as Map<String, dynamic>).map(
        (k, v) => MapEntry(k, v.toString()),
      );
      return _cache[code] = map;
    } catch (_) {
      return _cache[code] = {};
    }
  }

  @override
  Future<L10n> load(Locale locale) async {
    final fallback = await _load('en');
    final strings = locale.languageCode == 'en'
        ? fallback
        : await _load(locale.languageCode);
    return L10n(locale, strings, fallback);
  }

  @override
  bool shouldReload(_L10nDelegate old) => false;
}

extension L10nContext on BuildContext {
  L10n get l10n => L10n.of(this);
  String tr(String key, [Map<String, Object>? args]) =>
      L10n.of(this).tr(key, args);
}
