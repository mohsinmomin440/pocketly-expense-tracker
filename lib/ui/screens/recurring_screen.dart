import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/data_store.dart';
import '../../state/settings_controller.dart';
import '../widgets/common.dart';
import 'tx_editor_screen.dart';

class RecurringScreen extends StatelessWidget {
  const RecurringScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.tr('Recurring transactions'))),
      body: DataBuilder<List<RecurringRule>>(
        load: (s) => s.repo.recurringRules(),
        builder: (context, rules) {
          if (rules.isEmpty) {
            return EmptyState(
              icon: Icons.repeat_rounded,
              message: l10n.tr(
                'Rent, salary, subscriptions… Add a transaction and choose "Repeat" to have it recorded automatically.',
              ),
              action: l10n.tr('Add transaction'),
              onAction: () => TxEditorScreen.open(context),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            itemCount: rules.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, i) => _RuleCard(rule: rules[i]),
          );
        },
      ),
    );
  }
}

class _RuleCard extends StatelessWidget {
  const _RuleCard({required this.rule});
  final RecurringRule rule;

  @override
  Widget build(BuildContext context) {
    final store = context.read<DataStore>();
    final settings = context.read<SettingsController>();
    final l10n = context.l10n;
    final r = rule;
    final title = r.note.isNotEmpty
        ? r.note
        : r.type == TxType.transfer
        ? l10n.tr('Transfer')
        : store.categoryName(l10n, store.category(r.categoryId));
    final every = r.interval > 1
        ? l10n.tr('Every {n} × {f}', {
            'n': r.interval,
            'f': frequencyLabel(l10n, r.frequency),
          })
        : frequencyLabel(l10n, r.frequency);

    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
        leading: r.type == TxType.transfer
            ? CategoryAvatar(
                icon: Icons.swap_horiz_rounded,
                color: context.finance.transfer,
                size: 40,
              )
            : CategoryAvatar.of(store.category(r.categoryId), size: 40),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          r.active
              ? '$every · ${l10n.tr('Next')}: ${settings.formatDate(r.nextDate)}'
              : '$every · ${l10n.tr('Paused')}',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AmountText(
              r.amount,
              type: r.type,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            PopupMenuButton<String>(
              onSelected: (v) async {
                switch (v) {
                  case 'toggle':
                    await store.saveRecurring(
                      r.copyWith(
                        active: !r.active,
                        // Resuming skips the occurrences missed while paused.
                        nextDate:
                            !r.active && r.nextDate.isBefore(DateTime.now())
                            ? _nextFromNow(r)
                            : null,
                      ),
                    );
                  case 'edit':
                    if (context.mounted) await _editAmount(context, r);
                  case 'delete':
                    if (!context.mounted) return;
                    final ok = await confirm(
                      context,
                      title: l10n.tr('Delete'),
                      message: l10n.tr(
                        'Stop this recurring transaction? Transactions already recorded are kept.',
                      ),
                      confirmLabel: l10n.tr('Delete'),
                      destructive: true,
                    );
                    if (ok) await store.deleteRecurring(r.id!);
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'edit',
                  child: Text(l10n.tr('Change amount')),
                ),
                PopupMenuItem(
                  value: 'toggle',
                  child: Text(l10n.tr(r.active ? 'Pause' : 'Resume')),
                ),
                PopupMenuItem(value: 'delete', child: Text(l10n.tr('Delete'))),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static DateTime _nextFromNow(RecurringRule r) {
    var next = r.nextDate;
    final now = DateTime.now();
    var guard = 0;
    while (next.isBefore(now) && guard++ < 1000) {
      next = r.occurrenceAfter(next);
    }
    return next;
  }

  static Future<void> _editAmount(BuildContext context, RecurringRule r) async {
    final controller = TextEditingController(
      text: Money.toMajor(r.amount).toStringAsFixed(2),
    );
    final l10n = context.l10n;
    final store = context.read<DataStore>();
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.tr('Change amount')),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            prefixText: '${ctx.read<SettingsController>().money.symbol} ',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, Money.parse(controller.text)),
            child: Text(l10n.tr('Save')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (v == null || v <= 0) return;
    await store.saveRecurring(
      RecurringRule(
        id: r.id,
        type: r.type,
        amount: v,
        categoryId: r.categoryId,
        accountId: r.accountId,
        toAccountId: r.toAccountId,
        note: r.note,
        frequency: r.frequency,
        interval: r.interval,
        startDate: r.startDate,
        nextDate: r.nextDate,
        endDate: r.endDate,
        active: r.active,
      ),
    );
  }
}
