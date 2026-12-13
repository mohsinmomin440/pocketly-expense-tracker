import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:intl/intl.dart';
import 'package:local_auth/local_auth.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_info.dart';
import '../../core/l10n.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../services/backup_service.dart';
import '../../state/data_store.dart';
import '../../state/settings_controller.dart';
import '../widgets/floating_nav_bar.dart';
import '../widgets/app_logo.dart';
import '../widgets/common.dart';
import 'accounts_screen.dart';
import 'categories_screen.dart';
import 'lock_screen.dart';
import 'recurring_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsController>();
    final l10n = context.l10n;
    final lang = kLanguages.firstWhere((x) => x.code == s.locale.languageCode);

    Widget group(String title, List<Widget> tiles) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Text(
              l10n.tr(title),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: context.colors.primary,
              ),
            ),
          ),
          Card(child: Column(children: tiles)),
        ],
      ),
    );

    Widget tile(
      IconData icon,
      String title, {
      String? subtitle,
      VoidCallback? onTap,
      Widget? trailing,
      Color? color,
    }) => ListTile(
      leading: Icon(icon, color: color),
      title: Text(l10n.tr(title), style: TextStyle(color: color)),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing:
          trailing ??
          (onTap == null ? null : const Icon(Icons.chevron_right_rounded)),
      onTap: onTap,
    );

    void push(Widget w) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => w));

    return Scaffold(
      appBar: AppBar(title: Text(l10n.tr('More'))),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          navClearance(context, fab: false),
        ),
        children: [
          group('Manage', [
            tile(
              Icons.account_balance_wallet_rounded,
              'Accounts',
              onTap: () => push(const AccountsScreen()),
            ),
            tile(
              Icons.category_rounded,
              'Categories',
              onTap: () => push(const CategoriesScreen()),
            ),
            tile(
              Icons.repeat_rounded,
              'Recurring transactions',
              onTap: () => push(const RecurringScreen()),
            ),
          ]),
          group('Preferences', [
            tile(
              Icons.language_rounded,
              'Language',
              subtitle: '${lang.flag}  ${lang.name}',
              onTap: () => _pickLanguage(context),
            ),
            tile(
              Icons.payments_rounded,
              'Currency',
              subtitle: '${s.currencyCode} (${s.money.symbol})',
              onTap: () => _pickCurrency(context),
            ),
            tile(
              Icons.event_rounded,
              'Date format',
              subtitle: DateFormat(
                s.dateFormat,
                s.locale.languageCode,
              ).format(DateTime.now()),
              onTap: () => _pickDateFormat(context),
            ),
            tile(
              Icons.view_week_rounded,
              'First day of week',
              subtitle: DateFormat.EEEE(s.locale.languageCode).format(
                DateTime(2024, 1, s.firstWeekday),
              ), // 2024-01-01 is a Monday
              onTap: () => _pickFirstDay(context),
            ),
            tile(
              Icons.brightness_6_rounded,
              'Theme',
              subtitle: l10n.tr(switch (s.themeMode) {
                ThemeMode.system => 'System default',
                ThemeMode.light => 'Light',
                ThemeMode.dark => 'Dark',
              }),
              onTap: () => _pickTheme(context),
            ),
            ListTile(
              leading: const Icon(Icons.palette_rounded),
              title: Text(l10n.tr('Accent color')),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in kAccentColors)
                      GestureDetector(
                        onTap: () => s.setAccent(Color(c)),
                        child: CircleAvatar(
                          radius: 14,
                          backgroundColor: Color(c),
                          child: s.accent.toARGB32() == c
                              ? const Icon(
                                  Icons.check_rounded,
                                  size: 16,
                                  color: Colors.white,
                                )
                              : null,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ]),
          group('Security', [
            SwitchListTile(
              secondary: const Icon(Icons.lock_rounded),
              title: Text(l10n.tr('App lock (passcode)')),
              value: s.hasPasscode,
              onChanged: (v) async {
                if (v) {
                  final ok = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const PasscodeSetupScreen(),
                    ),
                  );
                  if (ok == true && context.mounted) {
                    showSnack(context, l10n.tr('App lock turned on'));
                  }
                } else {
                  await s.setPasscode(null);
                  if (context.mounted) {
                    showSnack(context, l10n.tr('App lock turned off'));
                  }
                }
              },
            ),
            if (s.hasPasscode)
              SwitchListTile(
                secondary: const Icon(Icons.fingerprint_rounded),
                title: Text(l10n.tr('Unlock with biometrics')),
                value: s.biometricUnlock,
                onChanged: (v) async {
                  if (v) {
                    final auth = LocalAuthentication();
                    final supported =
                        await auth.isDeviceSupported() &&
                        await auth.canCheckBiometrics;
                    if (!supported) {
                      if (context.mounted) {
                        showSnack(
                          context,
                          l10n.tr(
                            'Biometrics are not available on this device',
                          ),
                        );
                      }
                      return;
                    }
                  }
                  await s.setBiometricUnlock(v);
                },
              ),
            SwitchListTile(
              secondary: const Icon(Icons.visibility_off_rounded),
              title: Text(l10n.tr('Hide amounts on home screen')),
              value: s.hideAmounts,
              onChanged: s.setHideAmounts,
            ),
          ]),
          group('Data', [
            tile(
              Icons.table_view_rounded,
              'Export to CSV (Excel)',
              onTap: () async {
                try {
                  await BackupService(context.read<DataStore>())
                      .shareCsv(l10n, s.money);
                } catch (e) {
                  if (context.mounted) {
                    showSnack(context, '${l10n.tr('Export failed')}: $e');
                  }
                }
              },
            ),
            tile(
              Icons.backup_rounded,
              'Back up data',
              subtitle: l10n.tr(
                'Save a backup file to Drive, email or your phone',
              ),
              onTap: () async {
                try {
                  await BackupService(context.read<DataStore>()).shareBackup();
                } catch (e) {
                  if (context.mounted) {
                    showSnack(context, '${l10n.tr('Backup failed')}: $e');
                  }
                }
              },
            ),
            tile(
              Icons.restore_rounded,
              'Restore from backup',
              onTap: () => _restore(context),
            ),
          ]),
          group('Danger zone', [
            tile(
              Icons.restart_alt_rounded,
              'Restore default categories',
              color: context.colors.error,
              onTap: () async {
                final ok = await confirm(
                  context,
                  title: l10n.tr('Are you sure?'),
                  message: l10n.tr(
                    'Restore the default categories? Your transactions are kept and re-assigned by name; custom categories are removed.',
                  ),
                  confirmLabel: l10n.tr('Reset'),
                  destructive: true,
                );
                if (!ok || !context.mounted) return;
                await context.read<DataStore>().resetCategories();
                if (context.mounted) {
                  showSnack(context, l10n.tr('Default categories restored'));
                }
              },
            ),
            tile(
              Icons.delete_forever_rounded,
              'Erase all data',
              color: context.colors.error,
              onTap: () async {
                final ok = await confirm(
                  context,
                  title: l10n.tr('Are you sure?'),
                  message: l10n.tr(
                    'This permanently erases every transaction, account, budget and category. It can\'t be undone.',
                  ),
                  confirmLabel: l10n.tr('Delete'),
                  destructive: true,
                );
                if (!ok || !context.mounted) return;
                await context.read<DataStore>().deleteAllData();
                if (context.mounted) {
                  showSnack(context, l10n.tr('All data erased'));
                }
              },
            ),
          ]),
          group('About', [
            tile(
              Icons.share_rounded,
              'Share Pocketly',
              onTap: () {
                SharePlus.instance.share(
                  ShareParams(
                    text:
                        '${l10n.tr('Track your money with Pocketly')}\n'
                        '$kPlayStoreUrl',
                  ),
                );
              },
            ),
            // Android only until the app has its own App Store id (iOS needs it).
            if (defaultTargetPlatform == TargetPlatform.android)
              tile(
                Icons.star_rounded,
                'Rate Pocketly',
                onTap: () {
                  InAppReview.instance.openStoreListing();
                },
              ),
            tile(
              Icons.privacy_tip_outlined,
              'Privacy policy',
              trailing: const Icon(Icons.open_in_new_rounded, size: 20),
              onTap: () => _openLink(context, kPrivacyPolicyUrl),
            ),
            tile(
              Icons.description_outlined,
              'Open-source licenses',
              onTap: () => showLicensePage(
                context: context,
                applicationName: kAppName,
                applicationVersion: kAppVersion,
                applicationIcon: const Padding(
                  padding: EdgeInsets.all(12),
                  child: AppLogo(size: 64),
                ),
                applicationLegalese: '© 2026 $kDeveloperName. MIT License.',
              ),
            ),
          ]),
          const _Credits(),
        ],
      ),
    );
  }

  /// Opens [url] in the browser.
  static Future<void> _openLink(BuildContext context, String url) async {
    final ok = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && context.mounted) {
      showSnack(context, context.tr('Could not open the link'));
    }
  }

  Future<void> _restore(BuildContext context) async {
    final l10n = context.l10n;
    final store = context.read<DataStore>();
    final service = BackupService(store);
    try {
      final data = await service.pickBackup();
      if (data == null || !context.mounted) return;
      final txCount = (data['transactions'] as List?)?.length ?? 0;
      final ok = await confirm(
        context,
        title: l10n.tr('Restore from backup'),
        message: l10n.tr(
          'Replace all current data with this backup ({n} transactions)? This cannot be undone.',
          {'n': txCount},
        ),
        confirmLabel: l10n.tr('Restore'),
        destructive: true,
      );
      if (!ok) return;
      await store.importBackup(data);
      if (context.mounted) showSnack(context, l10n.tr('Backup restored'));
    } on FormatException {
      if (context.mounted) {
        showSnack(context, l10n.tr('This file is not a valid Pocketly backup'));
      }
    } catch (e) {
      if (context.mounted) {
        showSnack(context, '${l10n.tr('Restore failed')}: $e');
      }
    }
  }

  Future<T?> _choose<T>(
    BuildContext context,
    String title,
    List<(T, Widget)> options,
    T current,
  ) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: options.length > 8 ? 0.8 : 0.5,
        maxChildSize: 0.95,
        builder: (ctx, scroll) => Column(
          children: [
            Text(
              ctx.tr(title),
              style: ctx.text.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                controller: scroll,
                children: [
                  for (final (value, label) in options)
                    ListTile(
                      title: label,
                      trailing: value == current
                          ? Icon(
                              Icons.check_circle_rounded,
                              color: ctx.colors.primary,
                            )
                          : null,
                      onTap: () => Navigator.pop(ctx, value),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickLanguage(BuildContext context) async {
    final s = context.read<SettingsController>();
    final v = await _choose<String>(context, 'Choose language', [
      for (final l in kLanguages) (l.code, Text('${l.flag}   ${l.name}')),
    ], s.locale.languageCode);
    if (v != null) await s.setLanguage(v);
  }

  Future<void> _pickCurrency(BuildContext context) async {
    final s = context.read<SettingsController>();
    final v = await _choose<String>(context, 'Choose currency', [
      for (final c in kCurrencies)
        (
          c.code,
          Row(
            children: [
              SizedBox(
                width: 56,
                child: Text(
                  c.code,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Expanded(child: Text(c.name)),
              Text(c.symbol),
            ],
          ),
        ),
    ], s.currencyCode);
    if (v != null) await s.setCurrency(v);
  }

  Future<void> _pickDateFormat(BuildContext context) async {
    final s = context.read<SettingsController>();
    final now = DateTime.now();
    final v = await _choose<String>(context, 'Choose date format', [
      for (final f in kDateFormats)
        (f, Text(DateFormat(f, s.locale.languageCode).format(now))),
    ], s.dateFormat);
    if (v != null) await s.setDateFormat(v);
  }

  Future<void> _pickFirstDay(BuildContext context) async {
    final s = context.read<SettingsController>();
    final lang = s.locale.languageCode;
    final v = await _choose<int>(context, 'First day of week', [
      for (final d in [DateTime.monday, DateTime.saturday, DateTime.sunday])
        (d, Text(DateFormat.EEEE(lang).format(DateTime(2024, 1, d)))),
    ], s.firstWeekday);
    if (v != null) await s.setFirstWeekday(v);
  }

  Future<void> _pickTheme(BuildContext context) async {
    final s = context.read<SettingsController>();
    final v = await _choose<ThemeMode>(context, 'Theme', [
      (ThemeMode.system, Text(context.tr('System default'))),
      (ThemeMode.light, Text(context.tr('Light'))),
      (ThemeMode.dark, Text(context.tr('Dark'))),
    ], s.themeMode);
    if (v != null) await s.setThemeMode(v);
  }
}

/// "Developed by" footer at the bottom of the More tab.
class _Credits extends StatelessWidget {
  const _Credits();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const AppLogo(size: 56),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Flexible(
                        child: Text(
                          kAppName,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Version badge.
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'v$kAppVersion',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: colors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text.rich(
                    TextSpan(
                      text: '${context.tr('Developed by')} ',
                      children: [
                        TextSpan(
                          text: kDeveloperName,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: colors.onSurface,
                          ),
                        ),
                      ],
                    ),
                    style: TextStyle(color: colors.onSurfaceVariant),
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
