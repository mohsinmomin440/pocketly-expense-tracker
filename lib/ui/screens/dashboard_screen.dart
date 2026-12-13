import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/dates.dart';
import '../../core/icons.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/data_store.dart';
import '../../state/settings_controller.dart';
import '../home_shell.dart';
import '../widgets/floating_nav_bar.dart';
import '../widgets/common.dart';
import 'accounts_screen.dart';
import 'budgets_screen.dart';
import 'recurring_screen.dart';
import 'stats_screen.dart';
import 'tx_editor_screen.dart';

class _DashData {
  _DashData({
    required this.balances,
    required this.month,
    required this.monthToDatePrev,
    required this.today,
    required this.topCats,
    required this.recent,
    required this.budgets,
    required this.upcoming,
    required this.elapsed,
    required this.monthDays,
  });

  final Map<int, int> balances;
  final Totals month;
  final Totals monthToDatePrev;
  final Totals today;
  final List<CategoryTotal> topCats;
  final List<Txn> recent;
  final List<BudgetStatus> budgets;
  final List<RecurringRule> upcoming;
  final int elapsed;
  final int monthDays;
}

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  static Future<_DashData> _load(DataStore s, int firstWeekday) async {
    final now = DateTime.now();
    final month = Period.of(PeriodType.month, now);
    final elapsed = month.elapsedDays(now);
    final prev = month.previous;
    // Same number of days into last month, but never past its end (e.g. on
    // 31 March the comparison is all of February, not 1 Feb to 3 Mar).
    final prevMtdEnd = DateTime(
      prev.start.year,
      prev.start.month,
      prev.start.day + elapsed,
    );
    final prevMtd = DateRange(
      prev.start,
      prevMtdEnd.isAfter(prev.end) ? prev.end : prevMtdEnd,
    );
    final r = s.repo;
    final results = await Future.wait([
      r.accountBalances(),
      r.totals(month.range),
      r.totals(prevMtd),
      r.totals(Period.of(PeriodType.day, now).range),
      r.categoryTotals(month.range, TxType.expense),
      r.transactions(const TxFilter(), limit: 8),
      loadBudgetStatuses(s, firstWeekday),
      r.recurringRules(),
    ]);
    return _DashData(
      balances: results[0] as Map<int, int>,
      month: results[1] as Totals,
      monthToDatePrev: results[2] as Totals,
      today: results[3] as Totals,
      topCats: (results[4] as List<CategoryTotal>).take(5).toList(),
      recent: results[5] as List<Txn>,
      budgets: results[6] as List<BudgetStatus>,
      upcoming: (results[7] as List<RecurringRule>)
          .where((x) => x.active)
          .take(3)
          .toList(),
      elapsed: elapsed,
      monthDays: month.range.days,
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Overview')),
        actions: [
          IconButton(
            tooltip: context.tr(
              settings.hideAmounts ? 'Show amounts' : 'Hide amounts',
            ),
            onPressed: () => settings.setHideAmounts(!settings.hideAmounts),
            icon: Icon(
              settings.hideAmounts
                  ? Icons.visibility_off_rounded
                  : Icons.visibility_rounded,
            ),
          ),
        ],
      ),
      body: DataBuilder<_DashData>(
        deps: [settings.firstWeekday],
        load: (s) => _load(s, settings.firstWeekday),
        builder: (context, d) => ListView(
          padding: EdgeInsets.fromLTRB(16, 4, 16, navClearance(context)),
          children: [
            _BalanceHero(data: d),
            const SizedBox(height: 12),
            _AccountsStrip(balances: d.balances),
            const SizedBox(height: 12),
            _Insights(data: d),
            const SizedBox(height: 12),
            _BudgetsCard(budgets: d.budgets),
            const SizedBox(height: 12),
            if (d.topCats.isNotEmpty) ...[
              _TopCategories(data: d),
              const SizedBox(height: 12),
            ],
            if (d.upcoming.isNotEmpty) ...[
              _Upcoming(rules: d.upcoming),
              const SizedBox(height: 12),
            ],
            SectionCard(
              title: context.tr('Recent transactions'),
              action: d.recent.isEmpty ? null : context.tr('See all'),
              onAction: () => HomeShell.switchTab(context, 1),
              padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
              child: d.recent.isEmpty
                  ? EmptyState(
                      icon: Icons.receipt_long_rounded,
                      message: context.tr(
                        'No transactions yet. Tap + to add your first one.',
                      ),
                    )
                  : Column(
                      children: [
                        for (final t in d.recent)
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

class _BalanceHero extends StatelessWidget {
  const _BalanceHero({required this.data});
  final _DashData data;

  @override
  Widget build(BuildContext context) {
    final store = context.read<DataStore>();
    final settings = context.watch<SettingsController>();
    final total = store.accounts
        .where((a) => !a.archived)
        .fold<int>(0, (sum, a) => sum + (data.balances[a.id] ?? 0));
    // Always use the deep light-scheme primary so white text stays readable
    // in dark mode too (the dark-scheme primary is a pale pastel).
    final cs = ColorScheme.fromSeed(seedColor: settings.accent);
    String fmt(int v) =>
        settings.hideAmounts ? '••••••' : settings.money.format(v);
    final lang = context.l10n.locale.languageCode;

    Widget stat(IconData icon, String label, int value) => Expanded(
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: Colors.white, size: 18),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontSize: 12,
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    fmt(value),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          colors: [cs.primary, Color.lerp(cs.primary, cs.tertiary, 0.7)!],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: cs.primary.withValues(alpha: 0.3),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('Total balance'),
            style: TextStyle(color: Colors.white.withValues(alpha: 0.85)),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              fmt(total),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 34,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            DateFormat.yMMMM(lang).format(DateTime.now()),
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              stat(
                Icons.south_west_rounded,
                context.tr('Income'),
                data.month.income,
              ),
              const SizedBox(width: 12),
              stat(
                Icons.north_east_rounded,
                context.tr('Expense'),
                data.month.expense,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AccountsStrip extends StatelessWidget {
  const _AccountsStrip({required this.balances});
  final Map<int, int> balances;

  @override
  Widget build(BuildContext context) {
    final store = context.read<DataStore>();
    final accounts = store.activeAccounts;
    final settings = context.watch<SettingsController>();
    return SizedBox(
      height: 64,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final a in accounts)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AccountsScreen()),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        CategoryAvatar(
                          icon: iconFor(a.icon),
                          color: Color(a.color),
                          size: 36,
                        ),
                        const SizedBox(width: 10),
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              store.accountName(context.l10n, a),
                              style: TextStyle(
                                fontSize: 12,
                                color: context.colors.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              settings.hideAmounts
                                  ? '••••'
                                  : settings.money.format(balances[a.id] ?? 0),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => AccountEditor.open(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    const Icon(Icons.add_rounded),
                    const SizedBox(width: 6),
                    Text(context.tr('Account')),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Insights extends StatelessWidget {
  const _Insights({required this.data});
  final _DashData data;

  @override
  Widget build(BuildContext context) {
    final money = context.watch<SettingsController>().money;
    final f = context.finance;
    final avg = data.elapsed == 0 ? 0 : data.month.expense ~/ data.elapsed;
    final projected = avg * data.monthDays;
    final prev = data.monthToDatePrev.expense;
    final change = prev == 0 ? null : (data.month.expense - prev) / prev * 100;

    Widget tile(String label, String value, {Widget? extra}) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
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
              value,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
          ),
          ?extra,
        ],
      ),
    );

    return SectionCard(
      title: context.tr('This month at a glance'),
      action: context.tr('Analysis'),
      onAction: () => HomeShell.switchTab(context, 2),
      child: Column(
        children: [
          Row(
            children: [
              tile(context.tr('Spent today'), money.format(data.today.expense)),
              tile(context.tr('Daily average'), money.format(avg)),
              tile(context.tr('Projected'), money.format(projected)),
            ],
          ),
          if (change != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: (change > 0 ? f.expense : f.income).withValues(
                  alpha: 0.1,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    change > 0
                        ? Icons.trending_up_rounded
                        : Icons.trending_down_rounded,
                    color: change > 0 ? f.expense : f.income,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      context.tr(
                        change > 0
                            ? 'You spent {p}% more than this time last month'
                            : 'You spent {p}% less than this time last month',
                        {'p': change.abs().toStringAsFixed(0)},
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BudgetsCard extends StatelessWidget {
  const _BudgetsCard({required this.budgets});
  final List<BudgetStatus> budgets;

  @override
  Widget build(BuildContext context) {
    if (budgets.isEmpty) {
      return Card(
        child: ListTile(
          leading: CategoryAvatar(
            icon: Icons.savings_rounded,
            color: context.colors.primary,
            size: 40,
          ),
          title: Text(context.tr('Set a monthly budget')),
          subtitle: Text(context.tr('Get warned before you overspend')),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => BudgetEditor.open(context),
        ),
      );
    }
    return SectionCard(
      title: context.tr('Budgets'),
      action: context.tr('See all'),
      onAction: () => HomeShell.switchTab(context, 3),
      child: Column(
        children: [
          for (final b in budgets.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: BudgetProgress(status: b, dense: true),
            ),
        ],
      ),
    );
  }
}

class _TopCategories extends StatelessWidget {
  const _TopCategories({required this.data});
  final _DashData data;

  @override
  Widget build(BuildContext context) {
    final store = context.read<DataStore>();
    final money = context.watch<SettingsController>().money;
    final max = data.topCats.first.total;
    return SectionCard(
      title: context.tr('Top spending this month'),
      child: Column(
        children: [
          for (final c in data.topCats)
            InkWell(
              onTap: c.categoryId == null
                  ? null
                  : () => CategoryDetailScreen.open(
                      context,
                      c.categoryId!,
                      Period.of(PeriodType.month, DateTime.now()),
                    ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    CategoryAvatar.of(store.category(c.categoryId), size: 36),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  store.categoryName(
                                    context.l10n,
                                    store.category(c.categoryId),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                money.format(c.total),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: max == 0 ? 0 : c.total / max,
                              minHeight: 6,
                              color: Color(
                                store.category(c.categoryId)?.color ??
                                    0xFF90A4AE,
                              ),
                              backgroundColor:
                                  context.colors.surfaceContainerHighest,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Upcoming extends StatelessWidget {
  const _Upcoming({required this.rules});
  final List<RecurringRule> rules;

  @override
  Widget build(BuildContext context) {
    final store = context.read<DataStore>();
    final settings = context.read<SettingsController>();
    return SectionCard(
      title: context.tr('Upcoming'),
      action: context.tr('Manage'),
      onAction: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const RecurringScreen()),
      ),
      padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
      child: Column(
        children: [
          for (final r in rules)
            ListTile(
              leading: r.type == TxType.transfer
                  ? CategoryAvatar(
                      icon: Icons.swap_horiz_rounded,
                      color: context.finance.transfer,
                      size: 40,
                    )
                  : CategoryAvatar.of(store.category(r.categoryId), size: 40),
              title: Text(
                r.note.isNotEmpty
                    ? r.note
                    : r.type == TxType.transfer
                    ? context.tr('Transfer')
                    : store.categoryName(
                        context.l10n,
                        store.category(r.categoryId),
                      ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(settings.formatDate(r.nextDate)),
              trailing: AmountText(
                r.amount,
                type: r.type,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }
}
