import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/l10n.dart';
import 'core/theme.dart';
import 'state/data_store.dart';
import 'state/settings_controller.dart';
import 'ui/home_shell.dart';
import 'ui/screens/lock_screen.dart';

class PocketlyApp extends StatelessWidget {
  const PocketlyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsController>();
    return MaterialApp(
      title: 'Pocketly',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light, s.accent),
      darkTheme: buildTheme(Brightness.dark, s.accent),
      themeMode: s.themeMode,
      locale: s.locale,
      supportedLocales: [for (final l in kLanguages) l.locale],
      localizationsDelegates: const [
        L10n.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const LockGate(child: HomeShell()),
    );
  }
}

/// Shows the lock screen on launch and when returning after 30 seconds in
/// the background (if a passcode is set). Also processes recurring
/// transactions on resume, e.g. when the app stayed open past midnight.
class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.child});
  final Widget child;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  static const _relockAfter = Duration(seconds: 30);
  late bool _locked;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    _locked = context.read<SettingsController>().hasPasscode;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      context.read<DataStore>().processRecurring();
      final since = _pausedAt;
      _pausedAt = null;
      if (since != null &&
          DateTime.now().difference(since) > _relockAfter &&
          context.read<SettingsController>().hasPasscode) {
        setState(() => _locked = true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Keep the app alive underneath so state is not lost when locking.
        Offstage(
          offstage: _locked,
          child: TickerMode(enabled: !_locked, child: widget.child),
        ),
        if (_locked)
          LockScreen(onUnlocked: () => setState(() => _locked = false)),
      ],
    );
  }
}
