import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/dates.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/data_store.dart';
import '../../state/settings_controller.dart';
import '../widgets/floating_nav_bar.dart';
import '../widgets/common.dart';
import 'tx_editor_screen.dart';

class _StatsData {
  _StatsData(
    this.cats,
    this.totals,
    this.prevTotals,
    this.months,
    this.days,
    this.largest,
  );
  final List<CategoryTotal> cats;
  final Totals totals;
  final Totals prevTotals;
  final List<PeriodTotals> months;
  final List<PeriodTotals> days;
  final Txn? largest;
}

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  late Period _period;
  TxType _type = TxType.expense;
  int _touched = -1;

  @override
  void initState() {
    super.initState();
    _period = Period.of(
      PeriodType.month,
      DateTime.now(),
      firstWeekday: context.read<SettingsController>().firstWeekday,
    );
  }

  /// Trend window: 6 months ending with the selected period (or now for "all").
  static DateTime _trendStart(Period p) {
    final end = p.type == PeriodType.all ? DateTime.now() : dayBefore(p.end);
    return DateTime(end.year, end.month - 5);
  }

  static Future<_StatsData> _load(DataStore s, Period p, TxType type) async {
    final r = s.repo;
    final trendStart = _trendStart(p);
    final trendEnd = DateTime(trendStart.year, trendStart.month + 6);
    final showDays = p.type != PeriodType.all && p.range.days <= 92;
    final res = await Future.wait([
      r.categoryTotals(p.range, type),
      r.totals(p.range),
      p.type == PeriodType.all
          ? Future.value(const Totals())
          : r.totals(p.previous.range),
      r.monthlyTotals(DateRange(trendStart, trendEnd)),
      showDays ? r.dailyTotals(p.range) : Future.value(<PeriodTotals>[]),
      r.largestExpense(p.range),
    ]);
    return _StatsData(
      res[0] as List<CategoryTotal>,
      res[1] as Totals,
      res[2] as Totals,
      res[3] as List<PeriodTotals>,
      res[4] as List<PeriodTotals>,
      res[5] as Txn?,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.tr('Analysis'))),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 4, 16, navClearance(context)),
        children: [
          PeriodBar(
            period: _period,
            onChanged: (p) => setState(() {
              _period = p;
              _touched = -1;
            }),
          ),
          const SizedBox(height: 12),
          DataBuilder<_StatsData>(
            deps: [_period, _type],
            load: (s) => _load(s, _period, _type),
            builder: (context, d) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SummaryRow(
                  totals: d.totals,
                  prev: d.prevTotals,
                  period: _period,
                ),
                const SizedBox(height: 12),
                SectionCard(
                  child: Column(
                    children: [
                      SegmentedButton<TxType>(
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment(
                            value: TxType.expense,
                            label: Text(l10n.tr('Expense')),
                          ),
                          ButtonSegment(
                            value: TxType.income,
                            label: Text(l10n.tr('Income')),
                          ),
                        ],
                        selected: {_type},
                        onSelectionChanged: (s) => setState(() {
                          _type = s.first;
                          _touched = -1;
                        }),
                      ),
                      const SizedBox(height: 8),
                      if (d.cats.isEmpty)
                        EmptyState(
                          icon: Icons.donut_large_rounded,
                          message: l10n.tr('No data for this period'),
                        )
                      else ...[
                        _Donut(
                          cats: d.cats,
                          touched: _touched,
                          onTouch: (i) => setState(() => _touched = i),
                        ),
                        const SizedBox(height: 8),
                        for (var i = 0; i < d.cats.length; i++)
                          _LegendRow(
                            cat: d.cats[i],
                            total: d.cats.fold(0, (a, c) => a + c.total),
                            highlighted: i == _touched,
                            onTap: d.cats[i].categoryId == null
                                ? null
                                : () => CategoryDetailScreen.open(
                                    context,
                                    d.cats[i].categoryId!,
                                    _period,
                                  ),
                          ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (d.days.isNotEmpty) ...[
                  SectionCard(
                    title: l10n.tr('Daily spending'),
                    child: _DailyChart(days: d.days, period: _period),
                  ),
                  const SizedBox(height: 12),
                ],
                SectionCard(
                  title: l10n.tr('Income vs expense'),
                  child: _MonthlyChart(
                    months: d.months,
                    from:
                        _trendStart(_period).year * 100 +
                        _trendStart(_period).month,
                  ),
                ),
                const SizedBox(height: 12),
                _InsightsCard(data: d, period: _period, type: _type),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.totals,
    required this.prev,
    required this.period,
  });
  final Totals totals;
  final Totals prev;
  final Period period;

  @override
  Widget build(BuildContext context) {
    final money = context.watch<SettingsController>().money;
    final f = context.finance;
    final l10n = context.l10n;

    Widget box(
      String label,
      int value,
      int prevValue,
      Color color, {
      bool higherIsGood = true,
    }) {
      final hasPrev = period.type != PeriodType.all && prevValue != 0;
      final change = hasPrev
          ? (value - prevValue) / prevValue.abs() * 100
          : 0.0;
      final good = higherIsGood ? change >= 0 : change <= 0;
      return Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    money.format(value),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: color,
                    ),
                  ),
                ),
                if (hasPrev)
                  Text(
                    '${change >= 0 ? '▲' : '▼'} ${change.abs().toStringAsFixed(0)}%',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: good ? f.income : f.expense,
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        box(l10n.tr('Income'), totals.income, prev.income, f.income),
        const SizedBox(width: 8),
        box(
          l10n.tr('Expense'),
          totals.expense,
          prev.expense,
          f.expense,
          higherIsGood: false,
        ),
        const SizedBox(width: 8),
        box(
          l10n.tr('Balance'),
          totals.net,
          prev.net,
          totals.net >= 0 ? context.colors.primary : f.expense,
        ),
      ],
    );
  }
}

class _Donut extends StatelessWidget {
  const _Donut({
    required this.cats,
    required this.touched,
    required this.onTouch,
  });
  final List<CategoryTotal> cats;
  final int touched;
  final ValueChanged<int> onTouch;

  @override
  Widget build(BuildContext context) {
    final store = context.read<DataStore>();
    final money = context.watch<SettingsController>().money;
    final total = cats.fold<int>(0, (a, c) => a + c.total);
    final sel = touched >= 0 && touched < cats.length ? cats[touched] : null;
    return SizedBox(
      height: 220,
      child: Stack(
        alignment: Alignment.center,
        children: [
          PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 68,
              startDegreeOffset: -90,
              pieTouchData: PieTouchData(
                touchCallback: (event, resp) {
                  if (!event.isInterestedForInteractions) return;
                  final i = resp?.touchedSection?.touchedSectionIndex ?? -1;
                  if (i != touched) onTouch(i);
                },
              ),
              sections: [
                for (var i = 0; i < cats.length; i++)
                  PieChartSectionData(
                    value: cats[i].total.toDouble(),
                    color: Color(
                      store.category(cats[i].categoryId)?.color ?? 0xFF90A4AE,
                    ),
                    radius: i == touched ? 40 : 32,
                    showTitle: false,
                  ),
              ],
            ),
            duration: const Duration(milliseconds: 250),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 72),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  sel == null
                      ? context.tr('Total')
                      : store.categoryName(
                          context.l10n,
                          store.category(sel.categoryId),
                        ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: context.colors.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    money.format(sel?.total ?? total),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 20,
                    ),
                  ),
                ),
                if (sel != null)
                  Text(
                    '${(sel.total / total * 100).toStringAsFixed(1)}%',
                    style: TextStyle(
                      color: context.colors.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.cat,
    required this.total,
    required this.highlighted,
    this.onTap,
  });
  final CategoryTotal cat;
  final int total;
  final bool highlighted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final store = context.read<DataStore>();
    final money = context.watch<SettingsController>().money;
    final c = store.category(cat.categoryId);
    final pct = total == 0 ? 0.0 : cat.total / total;
    return Material(
      color: highlighted
          ? context.colors.primaryContainer.withValues(alpha: 0.4)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: Row(
            children: [
              CategoryAvatar.of(c, size: 38),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            store.categoryName(context.l10n, c),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text(
                          money.format(cat.total),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: pct,
                              minHeight: 5,
                              color: Color(c?.color ?? 0xFF90A4AE),
                              backgroundColor:
                                  context.colors.surfaceContainerHighest,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 92,
                          child: Text(
                            '${(pct * 100).toStringAsFixed(1)}% · ${cat.count}×',
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              fontSize: 12,
                              color: context.colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (onTap != null)
                const Icon(Icons.chevron_right_rounded, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _MonthlyChart extends StatelessWidget {
  const _MonthlyChart({
    required this.months,
    required this.from,
    this.count = 6,
    this.onlyExpense = false,
  });
  final List<PeriodTotals> months;

  /// First month shown (yyyyMM); always shows [count] months, empty or not.
  final int from;
  final int count;
  final bool onlyExpense;

  @override
  Widget build(BuildContext context) {
    final f = context.finance;
    final money = context.watch<SettingsController>().money;
    final lang = context.l10n.locale.languageCode;
    if (months.isEmpty) {
      return EmptyState(
        icon: Icons.bar_chart_rounded,
        message: context.tr('No data for this period'),
      );
    }
    final byKey = {for (final m in months) m.key: m};
    final keys = [
      for (var i = 0; i < count; i++)
        DateTime(from ~/ 100, from % 100 + i).year * 100 +
            DateTime(from ~/ 100, from % 100 + i).month,
    ];
    final maxY = months.fold<int>(
      1,
      (a, m) =>
          math.max(a, onlyExpense ? m.expense : math.max(m.income, m.expense)),
    );

    return SizedBox(
      height: 200,
      child: BarChart(
        BarChartData(
          maxY: maxY * 1.15,
          alignment: BarChartAlignment.spaceAround,
          gridData: FlGridData(
            drawVerticalLine: false,
            horizontalInterval: maxY / 3,
            getDrawingHorizontalLine: (_) => FlLine(
              color: context.colors.outlineVariant.withValues(alpha: 0.5),
              strokeWidth: 1,
            ),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 44,
                interval: maxY / 3,
                getTitlesWidget: (v, meta) => v >= meta.max
                    ? const SizedBox.shrink() // no label at the padded top edge
                    : SideTitleWidget(
                        meta: meta,
                        child: Text(
                          money.compact(v.round()),
                          style: TextStyle(
                            fontSize: 10,
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                      ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (v, meta) {
                  final k = keys[v.toInt()];
                  return SideTitleWidget(
                    meta: meta,
                    child: Text(
                      DateFormat.MMM(lang).format(DateTime(k ~/ 100, k % 100)),
                      style: const TextStyle(fontSize: 11),
                    ),
                  );
                },
              ),
            ),
          ),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => context.colors.inverseSurface,
              getTooltipItem: (group, gi, rod, ri) => BarTooltipItem(
                money.format(rod.toY.round()),
                TextStyle(
                  color: context.colors.onInverseSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < keys.length; i++)
              BarChartGroupData(
                x: i,
                barsSpace: 4,
                barRods: [
                  if (!onlyExpense)
                    BarChartRodData(
                      toY: (byKey[keys[i]]?.income ?? 0).toDouble(),
                      color: f.income,
                      width: 10,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  BarChartRodData(
                    toY: (byKey[keys[i]]?.expense ?? 0).toDouble(),
                    color: f.expense,
                    width: 10,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _DailyChart extends StatelessWidget {
  const _DailyChart({required this.days, required this.period});
  final List<PeriodTotals> days;
  final Period period;

  @override
  Widget build(BuildContext context) {
    final money = context.watch<SettingsController>().money;
    final f = context.finance;
    final byKey = {for (final d in days) d.key: d.expense};
    final n = period.range.days;
    final values = <double>[];
    for (var i = 0; i < n; i++) {
      final d = DateTime(
        period.start.year,
        period.start.month,
        period.start.day + i,
      );
      values.add((byKey[dayKey(d)] ?? 0).toDouble());
    }
    final maxY = values.fold<double>(1, math.max);
    // Average over days elapsed so far (matches the Insights card), not the
    // whole period, otherwise a current month looks artificially cheap.
    final elapsed = period.elapsedDays(DateTime.now()).clamp(1, n);
    final avg = values.fold<double>(0, (a, b) => a + b) / elapsed;
    final labelEvery = n <= 7 ? 1 : (n <= 31 ? 5 : 15);

    return SizedBox(
      height: 180,
      child: BarChart(
        BarChartData(
          maxY: maxY * 1.15,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          extraLinesData: ExtraLinesData(
            horizontalLines: [
              HorizontalLine(
                y: avg,
                color: context.colors.primary.withValues(alpha: 0.6),
                strokeWidth: 1.5,
                dashArray: [6, 4],
                label: HorizontalLineLabel(
                  show: true,
                  alignment: Alignment.topRight,
                  style: TextStyle(fontSize: 10, color: context.colors.primary),
                  labelResolver: (_) =>
                      '${context.tr('avg')} ${money.compact(avg.round())}',
                ),
              ),
            ],
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: const AxisTitles(),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (v, meta) {
                  final i = v.toInt();
                  if (i % labelEvery != 0) return const SizedBox.shrink();
                  final d = DateTime(
                    period.start.year,
                    period.start.month,
                    period.start.day + i,
                  );
                  return SideTitleWidget(
                    meta: meta,
                    child: Text(
                      '${d.day}',
                      style: const TextStyle(fontSize: 10),
                    ),
                  );
                },
              ),
            ),
          ),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => context.colors.inverseSurface,
              getTooltipItem: (group, gi, rod, ri) {
                final d = DateTime(
                  period.start.year,
                  period.start.month,
                  period.start.day + group.x,
                );
                return BarTooltipItem(
                  '${context.read<SettingsController>().formatDate(d)}\n${money.format(rod.toY.round())}',
                  TextStyle(
                    color: context.colors.onInverseSurface,
                    fontSize: 12,
                  ),
                );
              },
            ),
          ),
          barGroups: [
            for (var i = 0; i < values.length; i++)
              BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: values[i],
                    color: values[i] > avg * 1.5
                        ? f.expense
                        : f.expense.withValues(alpha: 0.55),
                    width: n > 40 ? 3 : (n > 14 ? 6 : 14),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _InsightsCard extends StatelessWidget {
  const _InsightsCard({
    required this.data,
    required this.period,
    required this.type,
  });
  final _StatsData data;
  final Period period;
  final TxType type;

  @override
  Widget build(BuildContext context) {
    final store = context.read<DataStore>();
    final settings = context.watch<SettingsController>();
    final money = settings.money;
    final l10n = context.l10n;
    final t = data.totals;
    final items = <(IconData, String)>[];

    final days = period.type == PeriodType.all
        ? 0
        : period.elapsedDays(DateTime.now());
    if (days > 0 && t.expense > 0) {
      items.add((
        Icons.calendar_today_rounded,
        l10n.tr('Average spending: {a} per day', {
          'a': money.format(t.expense ~/ days),
        }),
      ));
    }
    if (t.income > 0) {
      final rate = (t.income - t.expense) / t.income * 100;
      items.add((
        Icons.savings_rounded,
        l10n.tr(
          rate >= 0
              ? 'You saved {p}% of your income'
              : 'You spent {p}% more than you earned',
          {'p': rate.abs().toStringAsFixed(0)},
        ),
      ));
    }
    if (data.cats.isNotEmpty) {
      final top = data.cats.first;
      final total = data.cats.fold<int>(0, (a, c) => a + c.total);
      items.add((
        Icons.local_fire_department_rounded,
        l10n.tr(
          type == TxType.expense
              ? '{c} is your biggest expense ({p}%)'
              : '{c} is your top income source ({p}%)',
          {
            'c': store.categoryName(l10n, store.category(top.categoryId)),
            'p': (top.total / total * 100).toStringAsFixed(0),
          },
        ),
      ));
    }
    final big = data.largest;
    if (big != null) {
      items.add((
        Icons.receipt_rounded,
        l10n.tr('Largest expense: {a} on {d}', {
          'a': money.format(big.amount),
          'd': settings.formatDate(big.date),
        }),
      ));
    }
    if (period.containsToday &&
        period.type == PeriodType.month &&
        t.expense > 0 &&
        days > 0) {
      final projected = t.expense ~/ days * period.range.days;
      items.add((
        Icons.trending_up_rounded,
        l10n.tr('At this pace you will spend {a} this month', {
          'a': money.format(projected),
        }),
      ));
    }
    if (items.isEmpty) return const SizedBox.shrink();

    return SectionCard(
      title: l10n.tr('Insights'),
      child: Column(
        children: [
          for (final (icon, text) in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 20, color: context.colors.primary),
                  const SizedBox(width: 12),
                  Expanded(child: Text(text)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _CategoryDetailData {
  _CategoryDetailData(this.total, this.children, this.months, this.txns);
  final int total;
  final List<CategoryTotal> children;
  final List<PeriodTotals> months;
  final List<Txn> txns;
}

/// Drill-down for one category: sub-category split, 12-month trend and the
/// transactions in the period.
class CategoryDetailScreen extends StatefulWidget {
  const CategoryDetailScreen({
    super.key,
    required this.categoryId,
    required this.period,
  });
  final int categoryId;
  final Period period;

  static Future<void> open(
    BuildContext context,
    int categoryId,
    Period period,
  ) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) =>
          CategoryDetailScreen(categoryId: categoryId, period: period),
    ),
  );

  @override
  State<CategoryDetailScreen> createState() => _CategoryDetailScreenState();
}

class _CategoryDetailScreenState extends State<CategoryDetailScreen> {
  late Period _period = widget.period;

  static int _twelveMonthStart(Period p) {
    final end = p.type == PeriodType.all ? DateTime.now() : dayBefore(p.end);
    final s = DateTime(end.year, end.month - 11);
    return s.year * 100 + s.month;
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<DataStore>();
    final l10n = context.l10n;
    final cat = store.category(widget.categoryId);
    if (cat == null) return const Scaffold();
    final ids = store.withChildren(cat.id!);
    final type = cat.type;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            CategoryAvatar.of(cat, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                store.categoryName(l10n, cat),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      body: DataBuilder<_CategoryDetailData>(
        deps: [_period, widget.categoryId],
        load: (s) async {
          final now = DateTime.now();
          final end = _period.type == PeriodType.all
              ? now
              : dayBefore(_period.end);
          final res = await Future.wait([
            s.repo.filteredTotals(
              TxFilter(range: _period.range, categoryIds: ids, types: {type}),
            ),
            cat.isParent
                ? s.repo.categoryTotals(
                    _period.range,
                    type,
                    rollUp: false,
                    parentId: cat.id,
                  )
                : Future.value(<CategoryTotal>[]),
            s.repo.monthlyTotals(
              DateRange(
                DateTime(end.year, end.month - 11),
                DateTime(end.year, end.month + 1),
              ),
              categoryIds: ids,
            ),
            s.repo.transactions(
              TxFilter(range: _period.range, categoryIds: ids),
              limit: 200,
            ),
          ]);
          final totals = res[0] as Totals;
          return _CategoryDetailData(
            type == TxType.income ? totals.income : totals.expense,
            res[1] as List<CategoryTotal>,
            res[2] as List<PeriodTotals>,
            res[3] as List<Txn>,
          );
        },
        builder: (context, d) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            PeriodBar(
              period: _period,
              onChanged: (p) => setState(() => _period = p),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.tr('Total'),
                      style: TextStyle(color: context.colors.onSurfaceVariant),
                    ),
                    AmountText(
                      d.total,
                      type: type,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      l10n.tr('{n} transactions', {'n': d.txns.length}),
                      style: TextStyle(color: context.colors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
            if (d.children.length > 1) ...[
              const SizedBox(height: 12),
              SectionCard(
                title: l10n.tr('Breakdown'),
                child: Column(
                  children: [
                    for (final c in d.children)
                      _LegendRow(cat: c, total: d.total, highlighted: false),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            SectionCard(
              title: l10n.tr('Last 12 months'),
              child: _MonthlyChart(
                months: type == TxType.expense
                    ? d.months
                    // Income plotted in the single series slot.
                    : [
                        for (final m in d.months)
                          PeriodTotals(m.key, 0, m.income),
                      ],
                from: _twelveMonthStart(_period),
                count: 12,
                onlyExpense: true,
              ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: l10n.tr('Transactions'),
              padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
              child: d.txns.isEmpty
                  ? EmptyState(
                      icon: Icons.receipt_long_rounded,
                      message: l10n.tr('No data for this period'),
                    )
                  : Column(
                      children: [
                        for (final t in d.txns)
                          TxTile(
                            txn: t,
                            showDate: true,
                            onTap: () => TxEditorScreen.open(context, txn: t),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
