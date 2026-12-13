import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/dates.dart';
import '../../core/icons.dart';
import '../../core/l10n.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/data_store.dart';
import '../../state/settings_controller.dart';
import '../widgets/floating_nav_bar.dart';
import '../widgets/common.dart';
import 'tx_editor_screen.dart';

class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  bool _calendar = false;
  bool _searching = false;
  late Period _period;
  TxFilter _filter = const TxFilter();
  final _search = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _period = Period.of(
      PeriodType.month,
      DateTime.now(),
      firstWeekday: context.read<SettingsController>().firstWeekday,
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 300),
      () => setState(() => _filter = _filter.copyWith(query: v)),
    );
  }

  Future<void> _openFilters() async {
    final f = await showModalBottomSheet<TxFilter>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _FilterSheet(initial: _filter),
    );
    if (f != null) setState(() => _filter = f);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                controller: _search,
                autofocus: true,
                onChanged: _onSearch,
                decoration: InputDecoration(
                  hintText: l10n.tr('Search notes, categories, amounts'),
                  border: InputBorder.none,
                  filled: false,
                ),
              )
            : Text(l10n.tr('Transactions')),
        actions: [
          IconButton(
            tooltip: l10n.tr(_searching ? 'Close search' : 'Search'),
            onPressed: () => setState(() {
              _searching = !_searching;
              if (!_searching) {
                _search.clear();
                _filter = _filter.copyWith(query: '');
              } else {
                _calendar = false;
              }
            }),
            icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
          ),
          if (!_calendar)
            IconButton(
              tooltip: l10n.tr('Filter'),
              onPressed: _openFilters,
              icon: Badge(
                isLabelVisible: _filter.activeCount > 0,
                label: Text('${_filter.activeCount}'),
                child: const Icon(Icons.filter_list_rounded),
              ),
            ),
          IconButton(
            tooltip: l10n.tr(_calendar ? 'List view' : 'Calendar view'),
            onPressed: () => setState(() {
              _calendar = !_calendar;
              _searching = false;
              _search.clear();
              _filter = _filter.copyWith(query: '');
            }),
            icon: Icon(
              _calendar
                  ? Icons.view_list_rounded
                  : Icons.calendar_month_rounded,
            ),
          ),
        ],
      ),
      body: _calendar
          ? const _CalendarView()
          : Column(
              children: [
                if (!_searching)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: PeriodBar(
                      period: _period,
                      onChanged: (p) => setState(() => _period = p),
                    ),
                  ),
                Expanded(
                  child: _TxList(
                    // Search looks across all dates.
                    filter: _filter.copyWith(
                      range: () => _searching ? null : _period.range,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

/// Paged list grouped by day.
class _TxList extends StatefulWidget {
  const _TxList({required this.filter});
  final TxFilter filter;

  @override
  State<_TxList> createState() => _TxListState();
}

class _TxListState extends State<_TxList> {
  static const _page = 80;
  final _scroll = ScrollController();
  final List<Txn> _items = [];
  Totals _totals = const Totals();
  bool _hasMore = true;
  bool _loading = false;
  bool _loadedOnce = false;
  int _rev = -1;
  TxFilter? _lastFilter;
  int _token = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 600) {
        _loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Set<int> _textCats() => context.read<DataStore>().categoriesMatching(
    context.l10n,
    widget.filter.query,
  );

  Future<void> _reset() async {
    final token = ++_token;
    final store = context.read<DataStore>();
    final f = _resolved(store);
    final cats = _textCats();
    final res = await Future.wait([
      store.repo.transactions(f, limit: _page, textCategoryIds: cats),
      store.repo.filteredTotals(f, textCategoryIds: cats),
    ]);
    if (!mounted || token != _token) return;
    setState(() {
      _items
        ..clear()
        ..addAll(res[0] as List<Txn>);
      _totals = res[1] as Totals;
      _hasMore = _items.length == _page;
      _loadedOnce = true;
    });
  }

  /// Selecting a parent category includes its sub-categories.
  TxFilter _resolved(DataStore store) => widget.filter.copyWith(
    categoryIds: widget.filter.categoryIds.expand(store.withChildren).toSet(),
  );

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    _loading = true;
    final token = _token;
    final store = context.read<DataStore>();
    final more = await store.repo.transactions(
      _resolved(store),
      limit: _page,
      offset: _items.length,
      textCategoryIds: _textCats(),
    );
    _loading = false;
    if (!mounted || token != _token) return;
    setState(() {
      _items.addAll(more);
      _hasMore = more.length == _page;
    });
  }

  Future<void> _delete(Txn t) async {
    final store = context.read<DataStore>();
    final l10n = context.l10n;
    setState(() => _items.remove(t));
    await store.deleteTxn(t.id!);
    if (!mounted) return;
    showSnack(
      context,
      l10n.tr('Transaction deleted'),
      actionLabel: l10n.tr('Undo'),
      onAction: () => store.restoreTxns([t]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rev = context.select<DataStore, int>((s) => s.revision);
    final f = widget.filter;
    if (rev != _rev ||
        !identical(f, _lastFilter) && !_sameFilter(f, _lastFilter)) {
      _rev = rev;
      _lastFilter = f;
      _reset();
    }
    if (!_loadedOnce) return const Center(child: CircularProgressIndicator());

    final l10n = context.l10n;
    if (_items.isEmpty) {
      return ListView(
        padding: EdgeInsets.only(bottom: navClearance(context)),
        children: [
          EmptyState(
            icon: f.query.isNotEmpty || !f.isEmpty
                ? Icons.search_off_rounded
                : Icons.receipt_long_rounded,
            message: l10n.tr(
              f.query.isNotEmpty || !f.isEmpty
                  ? 'No transactions match your search'
                  : 'No transactions in this period',
            ),
          ),
        ],
      );
    }

    // Flatten into headers + rows.
    final rows = <Object>[];
    final dayNet = <int, int>{};
    for (final t in _items) {
      final k = dayKey(t.date);
      if (!dayNet.containsKey(k)) {
        rows.add(k);
        dayNet[k] = 0;
      }
      dayNet[k] = dayNet[k]! + t.signedAmount;
      rows.add(t);
    }
    final money = context.watch<SettingsController>().money;

    return RefreshIndicator(
      onRefresh: _reset,
      child: ListView.builder(
        controller: _scroll,
        padding: EdgeInsets.only(bottom: navClearance(context)),
        itemCount: rows.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) return _TotalsHeader(totals: _totals);
          final row = rows[i - 1];
          if (row is int) {
            final net = dayNet[row]!;
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      dayLabel(context, fromDayKey(row)),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (net != 0)
                    Text(
                      money.format(net, signed: true),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            );
          }
          final t = row as Txn;
          return Dismissible(
            key: ValueKey('tx${t.id}'),
            direction: DismissDirection.endToStart,
            background: Container(
              alignment: AlignmentDirectional.centerEnd,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              color: context.colors.errorContainer,
              child: Icon(
                Icons.delete_rounded,
                color: context.colors.onErrorContainer,
              ),
            ),
            onDismissed: (_) => _delete(t),
            child: TxTile(
              txn: t,
              onTap: () => TxEditorScreen.open(context, txn: t),
            ),
          );
        },
      ),
    );
  }

  static bool _sameFilter(TxFilter a, TxFilter? b) {
    if (b == null) return false;
    bool setEq<T>(Set<T> x, Set<T> y) =>
        x.length == y.length && x.containsAll(y);
    return a.range == b.range &&
        a.query == b.query &&
        a.minAmount == b.minAmount &&
        a.maxAmount == b.maxAmount &&
        setEq(a.types, b.types) &&
        setEq(a.categoryIds, b.categoryIds) &&
        setEq(a.accountIds, b.accountIds);
  }
}

class _TotalsHeader extends StatelessWidget {
  const _TotalsHeader({required this.totals});
  final Totals totals;

  @override
  Widget build(BuildContext context) {
    final f = context.finance;
    final money = context.watch<SettingsController>().money;
    final l10n = context.l10n;
    Widget cell(String label, String v, Color c) => Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: context.colors.onSurfaceVariant,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              v,
              style: TextStyle(fontWeight: FontWeight.w700, color: c),
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Row(
            children: [
              cell(l10n.tr('Income'), money.format(totals.income), f.income),
              cell(l10n.tr('Expense'), money.format(totals.expense), f.expense),
              cell(
                l10n.tr('Balance'),
                money.format(totals.net),
                totals.net >= 0 ? context.colors.primary : f.expense,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial});
  final TxFilter initial;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late final Set<TxType> _types = {...widget.initial.types};
  late final Set<int> _cats = {...widget.initial.categoryIds};
  late final Set<int> _accounts = {...widget.initial.accountIds};
  late final _min = TextEditingController(
    text: widget.initial.minAmount == null
        ? ''
        : Money.toMajor(widget.initial.minAmount!).toString(),
  );
  late final _max = TextEditingController(
    text: widget.initial.maxAmount == null
        ? ''
        : Money.toMajor(widget.initial.maxAmount!).toString(),
  );

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.read<DataStore>();
    final l10n = context.l10n;
    Widget label(String s) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(
        l10n.tr(s),
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
    );
    final cats = [
      ...store.parents(TxType.expense),
      ...store.parents(TxType.income),
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.tr('Filter'),
              style: context.text.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            label('Type'),
            Wrap(
              spacing: 8,
              children: [
                for (final t in TxType.values)
                  FilterChip(
                    label: Text(
                      l10n.tr(switch (t) {
                        TxType.expense => 'Expense',
                        TxType.income => 'Income',
                        TxType.transfer => 'Transfer',
                      }),
                    ),
                    selected: _types.contains(t),
                    onSelected: (v) =>
                        setState(() => v ? _types.add(t) : _types.remove(t)),
                  ),
              ],
            ),
            if (store.accounts.length > 1) ...[
              label('Accounts'),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final a in store.accounts)
                    FilterChip(
                      avatar: Icon(iconFor(a.icon), size: 18),
                      label: Text(store.accountName(l10n, a)),
                      selected: _accounts.contains(a.id),
                      onSelected: (v) => setState(
                        () => v ? _accounts.add(a.id!) : _accounts.remove(a.id),
                      ),
                    ),
                ],
              ),
            ],
            label('Categories'),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final c in cats)
                  FilterChip(
                    avatar: Icon(
                      iconFor(c.icon),
                      size: 18,
                      color: Color(c.color),
                    ),
                    label: Text(store.categoryName(l10n, c)),
                    selected: _cats.contains(c.id),
                    onSelected: (v) => setState(
                      () => v ? _cats.add(c.id!) : _cats.remove(c.id),
                    ),
                  ),
              ],
            ),
            label('Amount'),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _min,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(labelText: l10n.tr('Min')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _max,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(labelText: l10n.tr('Max')),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(64, 52),
                    ),
                    onPressed: () => Navigator.pop(
                      context,
                      TxFilter(
                        range: widget.initial.range,
                        query: widget.initial.query,
                      ),
                    ),
                    child: Text(l10n.tr('Clear')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(
                      context,
                      widget.initial.copyWith(
                        types: _types,
                        categoryIds: _cats,
                        accountIds: _accounts,
                        minAmount: () => Money.parse(_min.text),
                        maxAmount: () => Money.parse(_max.text),
                      ),
                    ),
                    child: Text(l10n.tr('Apply')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- calendar

class _CalendarView extends StatefulWidget {
  const _CalendarView();

  @override
  State<_CalendarView> createState() => _CalendarViewState();
}

class _CalendarViewState extends State<_CalendarView> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _selected = dateOnly(DateTime.now());

  @override
  Widget build(BuildContext context) {
    final fw = context.select<SettingsController, int>((s) => s.firstWeekday);
    final lang = context.l10n.locale.languageCode;
    final range = DateRange(_month, DateTime(_month.year, _month.month + 1));

    return ListView(
      padding: EdgeInsets.fromLTRB(12, 4, 12, navClearance(context)),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: () => setState(
                        () => _month = DateTime(_month.year, _month.month - 1),
                      ),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Expanded(
                      child: Text(
                        DateFormat.yMMMM(lang).format(_month),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => setState(
                        () => _month = DateTime(_month.year, _month.month + 1),
                      ),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
                DataBuilder<List<PeriodTotals>>(
                  deps: [range],
                  load: (s) => s.repo.dailyTotals(range),
                  loading: const SizedBox(height: 300),
                  builder: (context, days) => _MonthGrid(
                    month: _month,
                    firstWeekday: fw,
                    totals: {for (final d in days) d.key: d},
                    selected: _selected,
                    onSelect: (d) => setState(() => _selected = d),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Text(
                  dayLabel(context, _selected),
                  style: context.text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () => TxEditorScreen.open(context, date: _selected),
              icon: const Icon(Icons.add_rounded),
              label: Text(context.tr('Add')),
            ),
          ],
        ),
        DataBuilder<List<Txn>>(
          deps: [_selected],
          load: (s) => s.repo.transactions(
            TxFilter(range: Period.of(PeriodType.day, _selected).range),
            limit: 500,
          ),
          builder: (context, txns) => txns.isEmpty
              ? EmptyState(
                  icon: Icons.event_available_rounded,
                  message: context.tr('No transactions on this day'),
                )
              : Card(
                  child: Column(
                    children: [
                      for (final t in txns)
                        TxTile(
                          txn: t,
                          onTap: () => TxEditorScreen.open(context, txn: t),
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.firstWeekday,
    required this.totals,
    required this.selected,
    required this.onSelect,
  });

  final DateTime month;
  final int firstWeekday;
  final Map<int, PeriodTotals> totals;
  final DateTime selected;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final f = context.finance;
    final money = context.watch<SettingsController>().money;
    final lang = context.l10n.locale.languageCode;
    final start = startOfWeek(month, firstWeekday);
    final days = daysInMonth(month.year, month.month);
    final lead = calendarDaysBetween(start, DateTime(month.year, month.month));
    final cells = ((lead + days) / 7).ceil() * 7;
    final today = dateOnly(DateTime.now());

    return Column(
      children: [
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Center(
                  child: Text(
                    DateFormat.E(
                      lang,
                    ).format(DateTime(start.year, start.month, start.day + i)),
                    style: TextStyle(
                      fontSize: 12,
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (var w = 0; w < cells ~/ 7; w++)
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final d = DateTime(
                        start.year,
                        start.month,
                        start.day + w * 7 + i,
                      );
                      final inMonth = d.month == month.month;
                      final t = totals[dayKey(d)];
                      final isSel = isSameDay(d, selected);
                      final isToday = d == today;
                      return InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => onSelect(d),
                        child: Container(
                          height: 54,
                          margin: const EdgeInsets.all(1.5),
                          decoration: BoxDecoration(
                            color: isSel
                                ? context.colors.primaryContainer
                                : null,
                            borderRadius: BorderRadius.circular(10),
                            border: isToday
                                ? Border.all(
                                    color: context.colors.primary,
                                    width: 1.5,
                                  )
                                : null,
                          ),
                          child: Opacity(
                            opacity: inMonth ? 1 : 0.35,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '${d.day}',
                                  style: TextStyle(
                                    fontWeight: isToday
                                        ? FontWeight.w800
                                        : FontWeight.w500,
                                  ),
                                ),
                                if (t != null && t.expense > 0)
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      money.compact(t.expense),
                                      style: TextStyle(
                                        fontSize: 9,
                                        color: f.expense,
                                      ),
                                    ),
                                  ),
                                if (t != null && t.income > 0)
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      money.compact(t.income),
                                      style: TextStyle(
                                        fontSize: 9,
                                        color: f.income,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
