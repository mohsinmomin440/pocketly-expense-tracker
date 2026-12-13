import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/dates.dart';
import '../../core/l10n.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/data_store.dart';
import '../../state/settings_controller.dart';
import '../widgets/floating_nav_bar.dart';
import '../widgets/common.dart';
import '../widgets/pickers.dart';
import 'stats_screen.dart';

class BudgetStatus {
  BudgetStatus(this.budget, this.period, this.spent, this.now);

  final Budget budget;
  final Period period;
  final int spent;
  final DateTime now;

  int get remaining => budget.amount - spent;
  double get ratio => budget.amount <= 0 ? 0 : spent / budget.amount;
  bool get over => spent > budget.amount;

  int get daysLeft {
    final d = period.range.days - period.elapsedDays(now) + 1;
    return d < 1 ? 1 : d;
  }

  /// How much can still be spent per day to stay within the budget.
  int get perDayLeft => remaining <= 0 ? 0 : remaining ~/ daysLeft;

  /// Linear pace: where spending "should" be by today.
  double get expectedRatio =>
      period.range.days == 0 ? 0 : period.elapsedDays(now) / period.range.days;
}

Future<List<BudgetStatus>> loadBudgetStatuses(
  DataStore store,
  int firstWeekday,
) async {
  final now = DateTime.now();
  final budgets = await store.repo.budgets();
  return Future.wait(
    budgets.map((b) async {
      final p = Period.of(b.period.periodType, now, firstWeekday: firstWeekday);
      return BudgetStatus(b, p, await store.repo.spentFor(b, p.range), now);
    }),
  );
}

class BudgetsScreen extends StatelessWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final fw = context.select<SettingsController, int>((s) => s.firstWeekday);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Budgets')),
        actions: [
          IconButton(
            tooltip: context.tr('Add budget'),
            onPressed: () => BudgetEditor.open(context),
            icon: const Icon(Icons.add_circle_outline_rounded),
          ),
        ],
      ),
      body: DataBuilder<List<BudgetStatus>>(
        deps: [fw],
        load: (s) => loadBudgetStatuses(s, fw),
        builder: (context, list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.savings_rounded,
              message: context.tr(
                'Budgets help you keep spending in check. Create an overall budget or one per category.',
              ),
              action: context.tr('Add budget'),
              onAction: () => BudgetEditor.open(context),
            );
          }
          return ListView.separated(
            padding: EdgeInsets.fromLTRB(16, 4, 16, navClearance(context)),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, i) => Card(
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => BudgetEditor.open(context, budget: list[i].budget),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: BudgetProgress(status: list[i]),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class BudgetProgress extends StatelessWidget {
  const BudgetProgress({super.key, required this.status, this.dense = false});
  final BudgetStatus status;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final store = context.read<DataStore>();
    final money = context.watch<SettingsController>().money;
    final l10n = context.l10n;
    final f = context.finance;
    final s = status;
    final cat = store.category(s.budget.categoryId);
    final color = s.over
        ? f.expense
        : s.ratio > 0.85 || s.ratio > s.expectedRatio + 0.1
        ? f.warning
        : f.income;
    final name = cat == null
        ? l10n.tr('Overall spending')
        : store.categoryName(l10n, cat);
    final periodLabel = l10n.tr(switch (s.budget.period) {
      BudgetPeriod.weekly => 'Weekly',
      BudgetPeriod.monthly => 'Monthly',
      BudgetPeriod.yearly => 'Yearly',
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            cat == null
                ? CategoryAvatar(
                    icon: Icons.account_balance_wallet_rounded,
                    color: context.colors.primary,
                    size: dense ? 32 : 40,
                  )
                : CategoryAvatar.of(cat, size: dense ? 32 : 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (!dense)
                    Text(
                      periodLabel,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            Text(
              '${money.format(s.spent)} / ${money.compact(s.budget.amount)}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, c) {
            return Stack(
              clipBehavior: Clip.none,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: s.ratio.clamp(0, 1),
                    minHeight: dense ? 8 : 10,
                    color: color,
                    backgroundColor: context.colors.surfaceContainerHighest,
                  ),
                ),
                // Pace marker: where you "should" be today.
                if (s.period.containsToday)
                  Positioned(
                    left: (c.maxWidth * s.expectedRatio.clamp(0, 1)) - 1,
                    top: -3,
                    bottom: -3,
                    child: Container(
                      width: 2,
                      color: context.colors.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
              ],
            );
          },
        ),
        if (!dense) ...[
          const SizedBox(height: 8),
          Text(
            s.over
                ? l10n.tr('Over budget by {a}', {
                    'a': money.format(-s.remaining),
                  })
                : l10n.tr('{a} left · {d}/day for {n} days', {
                    'a': money.format(s.remaining),
                    'd': money.format(s.perDayLeft),
                    'n': s.daysLeft,
                  }),
            style: TextStyle(
              color: s.over ? f.expense : context.colors.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
        ],
      ],
    );
  }
}

class BudgetEditor extends StatefulWidget {
  const BudgetEditor({super.key, this.budget});
  final Budget? budget;

  static Future<void> open(BuildContext context, {Budget? budget}) =>
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => BudgetEditor(budget: budget),
      );

  @override
  State<BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends State<BudgetEditor> {
  int? _categoryId;
  late BudgetPeriod _period;
  final _amount = TextEditingController();

  @override
  void initState() {
    super.initState();
    _categoryId = widget.budget?.categoryId;
    _period = widget.budget?.period ?? BudgetPeriod.monthly;
    if (widget.budget != null) {
      _amount.text = Money.toMajor(widget.budget!.amount).toStringAsFixed(2);
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = Money.parse(_amount.text);
    if (amount == null || amount <= 0) {
      showSnack(context, context.tr('Enter an amount'));
      return;
    }
    final store = context.read<DataStore>();
    // One budget per category: replace an existing one for the same target.
    final existing = (await store.repo.budgets()).where(
      (b) => b.categoryId == _categoryId && b.id != widget.budget?.id,
    );
    for (final b in existing) {
      await store.repo.deleteBudget(b.id!);
    }
    await store.saveBudget(
      Budget(
        id: widget.budget?.id,
        categoryId: _categoryId,
        amount: amount,
        period: _period,
      ),
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.read<DataStore>();
    final l10n = context.l10n;
    final cat = store.category(_categoryId);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.tr(widget.budget == null ? 'Add budget' : 'Edit budget'),
            style: context.text.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          Card(
            color: context.colors.surfaceContainerHighest.withValues(
              alpha: 0.5,
            ),
            child: ListTile(
              leading: cat == null
                  ? CategoryAvatar(
                      icon: Icons.account_balance_wallet_rounded,
                      color: context.colors.primary,
                      size: 40,
                    )
                  : CategoryAvatar.of(cat, size: 40),
              title: Text(
                cat == null
                    ? l10n.tr('Overall spending')
                    : store.categoryPath(l10n, cat),
              ),
              subtitle: Text(l10n.tr('Tap to change')),
              trailing: cat == null
                  ? null
                  : IconButton(
                      tooltip: l10n.tr('Overall spending'),
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => setState(() => _categoryId = null),
                    ),
              onTap: () async {
                final id = await pickCategory(
                  context,
                  TxType.expense,
                  selected: _categoryId,
                );
                if (id != null) setState(() => _categoryId = id);
              },
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            autofocus: widget.budget == null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: l10n.tr('Amount'),
              prefixText: '${context.read<SettingsController>().money.symbol} ',
            ),
          ),
          const SizedBox(height: 12),
          SegmentedButton<BudgetPeriod>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: BudgetPeriod.weekly,
                label: Text(l10n.tr('Weekly')),
              ),
              ButtonSegment(
                value: BudgetPeriod.monthly,
                label: Text(l10n.tr('Monthly')),
              ),
              ButtonSegment(
                value: BudgetPeriod.yearly,
                label: Text(l10n.tr('Yearly')),
              ),
            ],
            selected: {_period},
            onSelectionChanged: (s) => setState(() => _period = s.first),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              if (widget.budget != null) ...[
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(64, 52),
                      foregroundColor: context.colors.error,
                    ),
                    onPressed: () async {
                      await store.deleteBudget(widget.budget!.id!);
                      if (context.mounted) Navigator.pop(context);
                    },
                    child: Text(l10n.tr('Delete')),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              if (widget.budget?.categoryId != null) ...[
                IconButton.filledTonal(
                  tooltip: l10n.tr('Details'),
                  onPressed: () => CategoryDetailScreen.open(
                    context,
                    widget.budget!.categoryId!,
                    Period.of(_period.periodType, DateTime.now()),
                  ),
                  icon: const Icon(Icons.insights_rounded),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: _save,
                  child: Text(l10n.tr('Save')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
