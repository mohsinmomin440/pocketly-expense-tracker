import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/dates.dart';
import '../../core/icons.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/data_store.dart';
import '../../state/settings_controller.dart';

/// Runs [load] against the store and rebuilds with the result. Reloads
/// automatically whenever data changes (store revision) or [deps] change,
/// keeping the previous result on screen meanwhile (no flicker).
class DataBuilder<T> extends StatefulWidget {
  const DataBuilder({
    super.key,
    required this.load,
    required this.builder,
    this.deps = const [],
    this.loading,
  });

  final Future<T> Function(DataStore store) load;
  final Widget Function(BuildContext context, T data) builder;
  final List<Object?> deps;
  final Widget? loading;

  @override
  State<DataBuilder<T>> createState() => _DataBuilderState<T>();
}

class _DataBuilderState<T> extends State<DataBuilder<T>> {
  T? _data;
  bool _hasData = false;
  int _rev = -1;
  List<Object?> _deps = const [];
  int _token = 0;
  Object? _error;

  void _reload(DataStore store) {
    final token = ++_token;
    widget
        .load(store)
        .then(
          (v) {
            if (!mounted || token != _token) return;
            setState(() {
              _data = v;
              _hasData = true;
              _error = null;
            });
          },
          onError: (Object e, StackTrace st) {
            debugPrint('DataBuilder error: $e\n$st');
            if (!mounted || token != _token) return;
            setState(() => _error = e);
          },
        );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.read<DataStore>();
    final rev = context.select<DataStore, int>((s) => s.revision);
    if (rev != _rev || !listEquals(_deps, widget.deps)) {
      _rev = rev;
      _deps = List.of(widget.deps);
      _reload(store);
    }
    if (_error != null && !_hasData) {
      return Center(child: Text('$_error'));
    }
    if (!_hasData) {
      return widget.loading ??
          const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: CircularProgressIndicator(),
            ),
          );
    }
    return widget.builder(context, _data as T);
  }
}

/// Formatted amount honouring currency, sign colors and privacy mode.
class AmountText extends StatelessWidget {
  const AmountText(
    this.amount, {
    super.key,
    this.type,
    this.style,
    this.signed = false,
    this.colored = true,
    this.compact = false,
    this.maskable = false,
  });

  final int amount;
  final TxType? type;
  final TextStyle? style;
  final bool signed;
  final bool colored;
  final bool compact;
  final bool maskable;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final f = context.finance;
    final value = switch (type) {
      TxType.expense => -amount,
      _ => amount,
    };
    var text = compact
        ? settings.money.compact(value)
        : settings.money.format(value, signed: signed && type == TxType.income);
    if (maskable && settings.hideAmounts) text = '••••••';
    Color? color;
    if (colored) {
      color = switch (type) {
        TxType.income => f.income,
        TxType.expense => f.expense,
        TxType.transfer => f.transfer,
        null => null,
      };
    }
    return Text(
      text,
      style: (style ?? const TextStyle()).copyWith(
        color: color,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class CategoryAvatar extends StatelessWidget {
  const CategoryAvatar({
    super.key,
    required this.icon,
    required this.color,
    this.size = 44,
  });

  factory CategoryAvatar.of(TxCategory? c, {double size = 44}) =>
      CategoryAvatar(
        icon: iconFor(c?.icon ?? 'category'),
        color: Color(c?.color ?? 0xFF90A4AE),
        size: size,
      );

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.28 : 0.16),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(
        icon,
        color: dark ? Color.lerp(color, Colors.white, 0.25) : color,
        size: size * 0.52,
      ),
    );
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    this.title,
    this.action,
    this.onAction,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final String? title;
  final String? action;
  final VoidCallback? onAction;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null)
              Padding(
                // Keep the title indented when the card body is edge-to-edge.
                padding: EdgeInsets.only(
                  bottom: 12,
                  left: padding.left == 0 ? 16 : 0,
                  right: padding.right == 0 ? 16 : 0,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title!,
                        style: context.text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (action != null)
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: onAction,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          child: Text(
                            action!,
                            style: TextStyle(
                              color: context.colors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            child,
          ],
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final String message;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 56, color: context.colors.outlineVariant),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.colors.onSurfaceVariant),
          ),
          if (action != null) ...[
            const SizedBox(height: 16),
            FilledButton.tonal(onPressed: onAction, child: Text(action!)),
          ],
        ],
      ),
    );
  }
}

/// One transaction row.
class TxTile extends StatelessWidget {
  const TxTile({
    super.key,
    required this.txn,
    this.onTap,
    this.showDate = false,
  });

  final Txn txn;
  final VoidCallback? onTap;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final store = context.read<DataStore>();
    final settings = context.read<SettingsController>();
    final l10n = context.l10n;
    final cat = store.category(txn.categoryId);
    final account = store.account(txn.accountId);

    final String title;
    final Widget avatar;
    if (txn.type == TxType.transfer) {
      title = l10n.tr('Transfer');
      avatar = CategoryAvatar(
        icon: Icons.swap_horiz_rounded,
        color: context.finance.transfer,
      );
    } else {
      title = store.categoryName(l10n, cat);
      avatar = CategoryAvatar.of(cat);
    }
    final sub = <String>[
      if (txn.note.isNotEmpty) txn.note,
      if (txn.type == TxType.transfer)
        '${store.accountName(l10n, account)} → ${store.accountName(l10n, store.account(txn.toAccountId))}'
      else if (store.accounts.length > 1)
        store.accountName(l10n, account),
    ];
    final when = showDate
        ? settings.formatDate(txn.date)
        : DateFormat.jm(l10n.locale.languageCode).format(txn.date);

    return ListTile(
      onTap: onTap,
      leading: avatar,
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        sub.isEmpty ? when : sub.join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          AmountText(
            txn.amount,
            type: txn.type,
            signed: true,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          ),
          if (sub.isNotEmpty)
            Text(
              when,
              style: TextStyle(
                fontSize: 12,
                color: context.colors.onSurfaceVariant,
              ),
            ),
          if (txn.recurringId != null)
            Icon(
              Icons.repeat_rounded,
              size: 14,
              color: context.colors.onSurfaceVariant,
            ),
        ],
      ),
    );
  }
}

/// "‹ December 2026 ›" period navigator with a type menu.
class PeriodBar extends StatelessWidget {
  const PeriodBar({
    super.key,
    required this.period,
    required this.onChanged,
    this.allowAll = true,
  });

  final Period period;
  final ValueChanged<Period> onChanged;
  final bool allowAll;

  static String label(BuildContext context, Period p) {
    final lang = context.l10n.locale.languageCode;
    final settings = context.read<SettingsController>();
    final now = DateTime.now();
    switch (p.type) {
      case PeriodType.day:
        if (isSameDay(p.start, now)) return context.tr('Today');
        return settings.formatDate(p.start);
      case PeriodType.week:
        final e = dayBefore(p.end);
        return '${DateFormat.MMMd(lang).format(p.start)} – ${DateFormat.MMMd(lang).format(e)}';
      case PeriodType.month:
        return DateFormat.yMMMM(lang).format(p.start);
      case PeriodType.quarter:
        return 'Q${(p.start.month - 1) ~/ 3 + 1} ${p.start.year}';
      case PeriodType.year:
        return '${p.start.year}';
      case PeriodType.all:
        return context.tr('All time');
      case PeriodType.custom:
        final e = dayBefore(p.end);
        return '${settings.formatDate(p.start)} – ${settings.formatDate(e)}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final fw = context.read<SettingsController>().firstWeekday;
    final types = [
      (PeriodType.day, 'Day'),
      (PeriodType.week, 'Week'),
      (PeriodType.month, 'Month'),
      (PeriodType.quarter, 'Quarter'),
      (PeriodType.year, 'Year'),
      if (allowAll) (PeriodType.all, 'All time'),
      (PeriodType.custom, 'Custom range'),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          children: [
            IconButton(
              tooltip: context.tr('Previous'),
              onPressed: period.canShift
                  ? () => onChanged(period.shift(-1))
                  : null,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: PopupMenuButton<PeriodType>(
                tooltip: context.tr('Change period'),
                onSelected: (t) async {
                  if (t == PeriodType.custom) {
                    final now = DateTime.now();
                    final r = await showDateRangePicker(
                      context: context,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(now.year + 5),
                      initialDateRange: period.type == PeriodType.all
                          ? null
                          : DateTimeRange(
                              start: period.start,
                              end: dayBefore(period.end),
                            ),
                    );
                    if (r != null) {
                      onChanged(
                        Period.custom(r.start, r.end, firstWeekday: fw),
                      );
                    }
                  } else {
                    final anchor =
                        period.type == PeriodType.all || period.containsToday
                        ? DateTime.now()
                        : period.start;
                    onChanged(Period.of(t, anchor, firstWeekday: fw));
                  }
                },
                itemBuilder: (_) => [
                  for (final (t, l) in types)
                    CheckedPopupMenuItem(
                      value: t,
                      checked: period.type == t,
                      child: Text(context.tr(l)),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          label(context, period),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.expand_more_rounded, size: 20),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: context.tr('Next'),
              onPressed: period.canShift
                  ? () => onChanged(period.shift(1))
                  : null,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
      ),
    );
  }
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(ctx.tr('Cancel')),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error,
                  foregroundColor: Theme.of(ctx).colorScheme.onError,
                )
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}

void showSnack(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(
    SnackBar(
      content: Text(message),
      action: actionLabel == null
          ? null
          : SnackBarAction(label: actionLabel, onPressed: onAction ?? () {}),
    ),
  );
}

/// Day header for grouped lists: "Today", "Yesterday" or a date.
String dayLabel(BuildContext context, DateTime d) {
  final now = DateTime.now();
  if (isSameDay(d, now)) return context.tr('Today');
  if (isSameDay(d, dayBefore(now))) {
    return context.tr('Yesterday');
  }
  final lang = context.l10n.locale.languageCode;
  return d.year == now.year
      ? DateFormat.MMMEd(lang).format(d)
      : DateFormat.yMMMEd(lang).format(d);
}
