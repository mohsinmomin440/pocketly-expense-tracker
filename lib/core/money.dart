import 'package:intl/intl.dart';

/// Amounts are stored as integer minor units (x100) so sums never suffer
/// from floating point drift (0.1 + 0.2 != 0.3).
class Money {
  Money._();

  static const int scale = 100;

  static int toMinor(double major) => (major * scale).round();

  static double toMajor(int minor) => minor / scale;

  /// Parses user input in English or European style: "1,234.50",
  /// "1.234,50", "1 234,5", "1'234.50", "1.234.567". Returns null if invalid.
  static int? parse(String input) {
    // Drop grouping spaces (incl. non-breaking/narrow) and Swiss apostrophes.
    var s = input.trim().replaceAll(RegExp(r"[\s  ']"), '');
    if (s.isEmpty) return null;
    final dot = s.lastIndexOf('.');
    final comma = s.lastIndexOf(',');
    if (dot >= 0 && comma >= 0) {
      // Both present: whichever comes last is the decimal separator.
      s = dot > comma
          ? s.replaceAll(',', '')
          : s.replaceAll('.', '').replaceAll(',', '.');
    } else if (comma >= 0) {
      // Only commas: a single one followed by 1-2 digits is a decimal mark,
      // otherwise they group thousands.
      s = RegExp(r'^[^,]*,\d{1,2}$').hasMatch(s)
          ? s.replaceAll(',', '.')
          : s.replaceAll(',', '');
    } else if ('.'.allMatches(s).length > 1) {
      // "1.234.567": dots can only be grouping.
      s = s.replaceAll('.', '');
    }
    final v = double.tryParse(s);
    if (v == null || v.isNaN || v.isInfinite) return null;
    return toMinor(v);
  }
}

class CurrencyInfo {
  const CurrencyInfo(this.code, this.name);
  final String code;
  final String name;

  String get symbol => NumberFormat.simpleCurrency(name: code).currencySymbol;
}

const List<CurrencyInfo> kCurrencies = [
  CurrencyInfo('USD', 'US Dollar'),
  CurrencyInfo('EUR', 'Euro'),
  CurrencyInfo('GBP', 'British Pound'),
  CurrencyInfo('INR', 'Indian Rupee'),
  CurrencyInfo('PKR', 'Pakistani Rupee'),
  CurrencyInfo('BDT', 'Bangladeshi Taka'),
  CurrencyInfo('NPR', 'Nepalese Rupee'),
  CurrencyInfo('LKR', 'Sri Lankan Rupee'),
  CurrencyInfo('AED', 'UAE Dirham'),
  CurrencyInfo('SAR', 'Saudi Riyal'),
  CurrencyInfo('QAR', 'Qatari Riyal'),
  CurrencyInfo('KWD', 'Kuwaiti Dinar'),
  CurrencyInfo('EGP', 'Egyptian Pound'),
  CurrencyInfo('TRY', 'Turkish Lira'),
  CurrencyInfo('RUB', 'Russian Ruble'),
  CurrencyInfo('UAH', 'Ukrainian Hryvnia'),
  CurrencyInfo('PLN', 'Polish Zloty'),
  CurrencyInfo('CHF', 'Swiss Franc'),
  CurrencyInfo('SEK', 'Swedish Krona'),
  CurrencyInfo('NOK', 'Norwegian Krone'),
  CurrencyInfo('DKK', 'Danish Krone'),
  CurrencyInfo('JPY', 'Japanese Yen'),
  CurrencyInfo('CNY', 'Chinese Yuan'),
  CurrencyInfo('HKD', 'Hong Kong Dollar'),
  CurrencyInfo('TWD', 'New Taiwan Dollar'),
  CurrencyInfo('KRW', 'South Korean Won'),
  CurrencyInfo('SGD', 'Singapore Dollar'),
  CurrencyInfo('MYR', 'Malaysian Ringgit'),
  CurrencyInfo('IDR', 'Indonesian Rupiah'),
  CurrencyInfo('THB', 'Thai Baht'),
  CurrencyInfo('VND', 'Vietnamese Dong'),
  CurrencyInfo('PHP', 'Philippine Peso'),
  CurrencyInfo('AUD', 'Australian Dollar'),
  CurrencyInfo('NZD', 'New Zealand Dollar'),
  CurrencyInfo('CAD', 'Canadian Dollar'),
  CurrencyInfo('MXN', 'Mexican Peso'),
  CurrencyInfo('BRL', 'Brazilian Real'),
  CurrencyInfo('ARS', 'Argentine Peso'),
  CurrencyInfo('CLP', 'Chilean Peso'),
  CurrencyInfo('COP', 'Colombian Peso'),
  CurrencyInfo('ZAR', 'South African Rand'),
  CurrencyInfo('NGN', 'Nigerian Naira'),
  CurrencyInfo('KES', 'Kenyan Shilling'),
];

/// Formats minor-unit amounts in the user's currency.
class MoneyFormatter {
  MoneyFormatter(this.currencyCode, {String? locale})
      : _full = NumberFormat.simpleCurrency(name: currencyCode, locale: locale),
        _compact = NumberFormat.compactSimpleCurrency(
            name: currencyCode, locale: locale),
        _plain = NumberFormat.decimalPatternDigits(
            locale: locale,
            decimalDigits:
                NumberFormat.simpleCurrency(name: currencyCode).decimalDigits ??
                    2);

  final String currencyCode;
  final NumberFormat _full;
  final NumberFormat _compact;
  final NumberFormat _plain;

  String get symbol => _full.currencySymbol;

  String format(int minor, {bool signed = false}) {
    final s = _full.format(Money.toMajor(minor.abs()));
    if (minor < 0) return '-$s';
    if (signed && minor > 0) return '+$s';
    return s;
  }

  /// "₹1.2K" style for charts and tight spaces.
  String compact(int minor) {
    final major = Money.toMajor(minor.abs());
    // Below 1,000 show whole units ("₹93") rather than "₹93.33".
    final s = major < 1000
        ? _full.format(major.roundToDouble()).replaceAll(RegExp(r"[.,]00$"), "")
        : _compact.format(major);
    return minor < 0 ? '-$s' : s;
  }

  /// Number only, no symbol.
  String plain(int minor) => _plain.format(Money.toMajor(minor));
}
