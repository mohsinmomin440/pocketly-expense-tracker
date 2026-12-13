/// Date helpers. All ranges are half-open: [start, end).
library;

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// yyyyMMdd integer, used as an indexed column for fast day/month grouping.
int dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

DateTime fromDayKey(int key) =>
    DateTime(key ~/ 10000, (key ~/ 100) % 100, key % 100);

int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

/// Adds months while clamping the day (Jan 31 + 1 month = Feb 28/29).
DateTime addMonths(DateTime d, int months, {int? anchorDay}) {
  final total = d.year * 12 + (d.month - 1) + months;
  final y = total ~/ 12;
  final m = total % 12 + 1;
  final day = anchorDay ?? d.day;
  final clamped = day > daysInMonth(y, m) ? daysInMonth(y, m) : day;
  return DateTime(y, m, clamped, d.hour, d.minute);
}

DateTime startOfWeek(DateTime d, int firstWeekday) {
  final day = dateOnly(d);
  final diff = (day.weekday - firstWeekday) % 7;
  return DateTime(day.year, day.month, day.day - diff);
}

/// The calendar day before [d] (midnight), safe across daylight saving changes.
DateTime dayBefore(DateTime d) => DateTime(d.year, d.month, d.day - 1);

/// Whole calendar days from [a] to [b]. Computed in UTC so that a daylight
/// saving change (a 23- or 25-hour day) cannot make `inDays` round wrongly.
int calendarDaysBetween(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

enum PeriodType { day, week, month, quarter, year, all, custom }

class DateRange {
  const DateRange(this.start, this.end);
  final DateTime start;
  final DateTime end;

  bool contains(DateTime d) => !d.isBefore(start) && d.isBefore(end);

  int get days => calendarDaysBetween(start, end);

  @override
  bool operator ==(Object other) =>
      other is DateRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

/// A navigable reporting period (this month, previous month, ...).
class Period {
  const Period._(this.type, this.range, this.firstWeekday);

  final PeriodType type;
  final DateRange range;
  final int firstWeekday;

  DateTime get start => range.start;
  DateTime get end => range.end;

  static final DateTime allStart = DateTime(1900);
  static final DateTime allEnd = DateTime(3000);

  factory Period.of(PeriodType type, DateTime anchor, {int firstWeekday = 1}) {
    final d = dateOnly(anchor);
    switch (type) {
      case PeriodType.day:
        return Period._(
          type,
          DateRange(d, DateTime(d.year, d.month, d.day + 1)),
          firstWeekday,
        );
      case PeriodType.week:
        final s = startOfWeek(d, firstWeekday);
        return Period._(
          type,
          DateRange(s, DateTime(s.year, s.month, s.day + 7)),
          firstWeekday,
        );
      case PeriodType.month:
        return Period._(
          type,
          DateRange(DateTime(d.year, d.month), DateTime(d.year, d.month + 1)),
          firstWeekday,
        );
      case PeriodType.quarter:
        final qm = ((d.month - 1) ~/ 3) * 3 + 1;
        return Period._(
          type,
          DateRange(DateTime(d.year, qm), DateTime(d.year, qm + 3)),
          firstWeekday,
        );
      case PeriodType.year:
        return Period._(
          type,
          DateRange(DateTime(d.year), DateTime(d.year + 1)),
          firstWeekday,
        );
      case PeriodType.all:
      case PeriodType.custom:
        return Period._(
          PeriodType.all,
          DateRange(allStart, allEnd),
          firstWeekday,
        );
    }
  }

  factory Period.custom(
    DateTime start,
    DateTime endInclusive, {
    int firstWeekday = 1,
  }) {
    final e = dateOnly(endInclusive);
    return Period._(
      PeriodType.custom,
      DateRange(dateOnly(start), DateTime(e.year, e.month, e.day + 1)),
      firstWeekday,
    );
  }

  bool get canShift => type != PeriodType.all && type != PeriodType.custom;

  Period shift(int delta) {
    switch (type) {
      case PeriodType.day:
        return Period.of(
          type,
          DateTime(start.year, start.month, start.day + delta),
          firstWeekday: firstWeekday,
        );
      case PeriodType.week:
        return Period.of(
          type,
          DateTime(start.year, start.month, start.day + 7 * delta),
          firstWeekday: firstWeekday,
        );
      case PeriodType.month:
        return Period.of(
          type,
          DateTime(start.year, start.month + delta),
          firstWeekday: firstWeekday,
        );
      case PeriodType.quarter:
        return Period.of(
          type,
          DateTime(start.year, start.month + 3 * delta),
          firstWeekday: firstWeekday,
        );
      case PeriodType.year:
        return Period.of(
          type,
          DateTime(start.year + delta),
          firstWeekday: firstWeekday,
        );
      case PeriodType.all:
      case PeriodType.custom:
        return this;
    }
  }

  /// The equally long period just before this one (for comparisons).
  Period get previous {
    if (canShift) return shift(-1);
    if (type == PeriodType.custom) {
      final len = range.days;
      return Period.custom(
        DateTime(start.year, start.month, start.day - len),
        DateTime(start.year, start.month, start.day - 1),
        firstWeekday: firstWeekday,
      );
    }
    return this;
  }

  bool get containsToday => range.contains(DateTime.now());

  /// Days that have elapsed so far (for averages); whole length if past.
  int elapsedDays(DateTime now) {
    if (type == PeriodType.all) return 0;
    if (!now.isBefore(end)) return range.days;
    if (now.isBefore(start)) return 0;
    return calendarDaysBetween(start, now) + 1;
  }

  @override
  bool operator ==(Object other) =>
      other is Period && other.type == type && other.range == range;

  @override
  int get hashCode => Object.hash(type, range);
}
