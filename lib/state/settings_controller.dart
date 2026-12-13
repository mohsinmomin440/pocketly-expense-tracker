import 'dart:convert';
import 'dart:io' show Platform;

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/l10n.dart';
import '../core/money.dart';
import '../core/theme.dart';

const kDateFormats = [
  'dd/MM/yyyy',
  'MM/dd/yyyy',
  'yyyy-MM-dd',
  'd MMM yyyy',
  'MMM d, yyyy',
  'EEE, d MMM',
];

class SettingsController extends ChangeNotifier {
  SettingsController(this._prefs);

  final SharedPreferences _prefs;

  static const _kLang = 'languageCode';
  static const _kCurrency = 'currencyCode';
  static const _kDateFormat = 'dateFormat';
  static const _kTheme = 'themeMode';
  static const _kAccent = 'accentColor';
  static const _kPasscode = 'passcodeHash';
  static const _kBiometric = 'biometricUnlock';
  static const _kFirstWeekday = 'firstWeekday';
  static const _kHideAmounts = 'hideAmounts';
  static const _kLaunches = 'launchCount';

  static Future<SettingsController> load() async {
    final prefs = await SharedPreferences.getInstance();
    final c = SettingsController(prefs);
    await prefs.setInt(_kLaunches, (prefs.getInt(_kLaunches) ?? 0) + 1);
    return c;
  }

  // ------------------------------------------------------------------ values

  Locale get locale {
    final code = _prefs.getString(_kLang) ?? _deviceLanguage();
    final lang = kLanguages.firstWhere(
      (l) => l.code == code,
      orElse: () => kLanguages.first,
    );
    return lang.locale;
  }

  String get currencyCode => _prefs.getString(_kCurrency) ?? _deviceCurrency();

  String get dateFormat => _prefs.getString(_kDateFormat) ?? 'dd/MM/yyyy';

  ThemeMode get themeMode =>
      ThemeMode.values[(_prefs.getInt(_kTheme) ?? 0).clamp(0, 2)];

  Color get accent => Color(_prefs.getInt(_kAccent) ?? kAccentColors.first);

  bool get hasPasscode => (_prefs.getString(_kPasscode) ?? '').isNotEmpty;

  bool get biometricUnlock => _prefs.getBool(_kBiometric) ?? false;

  /// DateTime.monday (1) ... DateTime.sunday (7).
  int get firstWeekday => _prefs.getInt(_kFirstWeekday) ?? DateTime.monday;

  /// Privacy mode: masks balances on the dashboard.
  bool get hideAmounts => _prefs.getBool(_kHideAmounts) ?? false;

  int get launchCount => _prefs.getInt(_kLaunches) ?? 0;

  late MoneyFormatter _money = MoneyFormatter(currencyCode);
  MoneyFormatter get money => _money;

  DateFormat get dateFmt => DateFormat(dateFormat, locale.languageCode);

  String formatDate(DateTime d) => dateFmt.format(d);

  // ----------------------------------------------------------------- setters

  Future<void> setLanguage(String code) async {
    await _prefs.setString(_kLang, code);
    notifyListeners();
  }

  Future<void> setCurrency(String code) async {
    await _prefs.setString(_kCurrency, code);
    _money = MoneyFormatter(code);
    notifyListeners();
  }

  Future<void> setDateFormat(String f) async {
    await _prefs.setString(_kDateFormat, f);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode m) async {
    await _prefs.setInt(_kTheme, m.index);
    notifyListeners();
  }

  Future<void> setAccent(Color c) async {
    await _prefs.setInt(_kAccent, c.toARGB32());
    notifyListeners();
  }

  Future<void> setFirstWeekday(int d) async {
    await _prefs.setInt(_kFirstWeekday, d);
    notifyListeners();
  }

  Future<void> setHideAmounts(bool v) async {
    await _prefs.setBool(_kHideAmounts, v);
    notifyListeners();
  }

  Future<void> setBiometricUnlock(bool v) async {
    await _prefs.setBool(_kBiometric, v);
    notifyListeners();
  }

  // ---------------------------------------------------------------- passcode

  /// Passcodes are stored as salted SHA-256 hashes, never in plain text.
  static String _hash(String code, String salt) =>
      sha256.convert(utf8.encode('$salt:$code')).toString();

  Future<void> setPasscode(String? code) async {
    if (code == null || code.isEmpty) {
      await _prefs.remove(_kPasscode);
      await _prefs.setBool(_kBiometric, false);
    } else {
      final salt = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
      await _prefs.setString(_kPasscode, '$salt\$${_hash(code, salt)}');
    }
    notifyListeners();
  }

  bool verifyPasscode(String code) {
    final stored = _prefs.getString(_kPasscode) ?? '';
    final i = stored.indexOf(r'$');
    if (i < 0) return false;
    return _hash(code, stored.substring(0, i)) == stored.substring(i + 1);
  }

  // Brute-force protection. Kept in prefs so that restarting the app does not
  // reset it: a 4-digit PIN has only 10,000 combinations.
  static const _kPinFailures = 'pinFailures';
  // Remaining lockout, not an end time: a wall-clock deadline could be
  // skipped by moving the phone's clock forward.
  static const _kPinLockRemainingMs = 'pinLockRemainingMs';

  /// Monotonic clock: unaffected by the user changing the system time.
  static final Stopwatch _monotonic = Stopwatch()..start();
  Duration? _lockEndsAt; // on [_monotonic]
  int _lastSavedLockSecs = -1;

  /// How long the PIN pad stays locked, or null if it is not locked out.
  ///
  /// The lockout counts down only while the app is open (on a monotonic
  /// clock) and the remainder is saved, so neither restarting the app nor
  /// changing the system time shortens it.
  Duration? get pinLockRemaining {
    if (_lockEndsAt == null) {
      final ms = _prefs.getInt(_kPinLockRemainingMs) ?? 0;
      if (ms <= 0) return null;
      _lockEndsAt = _monotonic.elapsed + Duration(milliseconds: ms);
    }
    final left = _lockEndsAt! - _monotonic.elapsed;
    if (left <= Duration.zero) {
      _lockEndsAt = null;
      _lastSavedLockSecs = -1;
      _prefs.remove(_kPinLockRemainingMs);
      return null;
    }
    // Persist progress about once a second (the lock screen polls this).
    if (left.inSeconds != _lastSavedLockSecs) {
      _lastSavedLockSecs = left.inSeconds;
      _prefs.setInt(_kPinLockRemainingMs, left.inMilliseconds);
    }
    return left;
  }

  /// Records a wrong PIN. Every 5th failure starts a lockout that grows:
  /// 30 s, 1 min, 5 min, then 15 min.
  Future<void> recordPinFailure() async {
    final n = (_prefs.getInt(_kPinFailures) ?? 0) + 1;
    await _prefs.setInt(_kPinFailures, n);
    if (n % 5 == 0) {
      const steps = [30, 60, 300, 900];
      final lock = Duration(
        seconds: steps[(n ~/ 5 - 1).clamp(0, steps.length - 1)],
      );
      _lockEndsAt = _monotonic.elapsed + lock;
      _lastSavedLockSecs = lock.inSeconds;
      await _prefs.setInt(_kPinLockRemainingMs, lock.inMilliseconds);
    }
  }

  Future<void> resetPinFailures() async {
    _lockEndsAt = null;
    _lastSavedLockSecs = -1;
    await _prefs.remove(_kPinFailures);
    await _prefs.remove(_kPinLockRemainingMs);
  }

  static String _deviceLanguage() {
    try {
      final code = Platform.localeName.split(RegExp('[_-]')).first;
      return kLanguages.any((l) => l.code == code) ? code : 'en';
    } catch (_) {
      return 'en';
    }
  }

  static String _deviceCurrency() {
    try {
      final code = NumberFormat.simpleCurrency(locale: Platform.localeName)
          .currencyName;
      if (code != null && code.length == 3) return code;
    } catch (_) {}
    return 'USD';
  }
}
