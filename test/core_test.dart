import 'package:flutter_test/flutter_test.dart';
import 'package:pocketly/core/calculator.dart';
import 'package:pocketly/core/dates.dart';
import 'package:pocketly/core/money.dart';

void main() {
  group('Calculator', () {
    test('respects precedence', () {
      expect(Calculator.evaluate('12+3×4'), 24);
      expect(Calculator.evaluate('10-4÷2'), 8);
      expect(Calculator.evaluate('1.5×2'), 3);
    });
    test('ignores a trailing operator and rejects junk', () {
      expect(Calculator.evaluate('12+'), 12);
      expect(Calculator.evaluate('5÷0'), isNull);
      expect(Calculator.evaluate('abc'), isNull);
      expect(Calculator.evaluate('1..2'), isNull);
    });
  });

  group('Money', () {
    test('parses user input to cents', () {
      expect(Money.parse('1,234.50'), 123450);
      expect(Money.parse('12,5'), 1250);
      expect(Money.parse('0.1'), 10);
      // European style (was parsed ~1000x too small).
      expect(Money.parse('1.234,56'), 123456);
      expect(Money.parse('1.234.567'), 123456700);
      expect(Money.parse('1 234,5'), 123450);
      expect(Money.parse("1'234.50"), 123450);
      expect(Money.parse('1,234,567'), 123456700);
      expect(Money.parse(''), isNull);
      expect(Money.parse('x'), isNull);
    });
    test('formats', () {
      final f = MoneyFormatter('USD', locale: 'en_US');
      expect(f.format(123456), r'$1,234.56');
      expect(f.format(-500), r'-$5.00');
      expect(f.format(500, signed: true), r'+$5.00');
    });
  });

  group('Period', () {
    test('month & navigation', () {
      final p = Period.of(PeriodType.month, DateTime(2026, 12, 13));
      expect(p.start, DateTime(2026, 12));
      expect(p.end, DateTime(2027, 1));
      expect(p.shift(1).start, DateTime(2027, 1));
      expect(p.previous.start, DateTime(2026, 11));
    });
    test('week honours first weekday', () {
      // 2026-12-13 is a Sunday.
      final mon = Period.of(PeriodType.week, DateTime(2026, 12, 13));
      expect(mon.start, DateTime(2026, 12, 7));
      final sun = Period.of(PeriodType.week, DateTime(2026, 12, 13),
          firstWeekday: DateTime.sunday);
      expect(sun.start, DateTime(2026, 12, 13));
    });
    test('quarter', () {
      final q = Period.of(PeriodType.quarter, DateTime(2026, 8, 1));
      expect(q.start, DateTime(2026, 7));
      expect(q.end, DateTime(2026, 10));
    });
    test('addMonths clamps to month end', () {
      expect(addMonths(DateTime(2026, 1, 31), 1), DateTime(2026, 2, 28));
      expect(addMonths(DateTime(2026, 2, 28), 1, anchorDay: 31),
          DateTime(2026, 3, 31));
      expect(addMonths(DateTime(2026, 11, 15), 3), DateTime(2027, 2, 15));
    });
    test('elapsed days', () {
      final p = Period.of(PeriodType.month, DateTime(2026, 12, 1));
      expect(p.elapsedDays(DateTime(2026, 12, 13, 18)), 13);
      expect(p.elapsedDays(DateTime(2027, 2, 1)), 31);
    });
  });

  test("calendar days ignore DST and day-before stays on midnight", () {
    // March always has 31 days and every month range counts them all.
    final march = Period.of(PeriodType.month, DateTime(2027, 3, 15));
    expect(march.range.days, 31);
    expect(march.elapsedDays(DateTime(2027, 3, 31, 23)), 31);
    expect(calendarDaysBetween(DateTime(2024, 3, 30), DateTime(2024, 4, 2)), 3);
    expect(dayBefore(DateTime(2024, 4, 1)), DateTime(2024, 3, 31));
    expect(dayBefore(DateTime(2024, 3, 1)), DateTime(2024, 2, 29));
  });
}
