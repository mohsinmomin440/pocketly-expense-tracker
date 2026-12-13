import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../app.dart';
import '../data/database.dart';
import '../data/repository.dart';
import '../state/data_store.dart';
import '../state/settings_controller.dart';
import 'widgets/app_logo.dart';

class _Boot {
  _Boot(this.settings, this.store);
  final SettingsController settings;
  final DataStore store;
}

/// Loads settings + database while playing the logo animation, then
/// cross-fades into the app. Loading runs in parallel with the animation, so
/// the animation adds no time once the data is ready.
class StartupApp extends StatefulWidget {
  const StartupApp({super.key});

  @override
  State<StartupApp> createState() => _StartupAppState();
}

class _StartupAppState extends State<StartupApp> with TickerProviderStateMixin {
  static const _introDuration = Duration(milliseconds: 1500);
  static const _exitDuration = Duration(milliseconds: 550);

  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: _introDuration,
  );
  late final AnimationController _exit = AnimationController(
    vsync: this,
    duration: _exitDuration,
  );

  _Boot? _boot;
  Object? _error;
  bool _splashGone = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final reduceMotion =
        ui.PlatformDispatcher.instance.accessibilityFeatures.disableAnimations;
    final introDone = reduceMotion
        ? Future<void>.value()
        : _intro.forward().orCancel.catchError((_) {});
    if (reduceMotion) _intro.value = 1;
    try {
      final boot = await _load();
      await introDone;
      if (!mounted) return;
      setState(() => _boot = boot);
      // Let the app build its first frame underneath before revealing it.
      await WidgetsBinding.instance.endOfFrame;
      if (reduceMotion) {
        _exit.value = 1;
      } else {
        await _exit.forward().orCancel.catchError((_) {});
      }
      if (mounted) setState(() => _splashGone = true);
    } catch (e, st) {
      debugPrint('Startup failed: $e\n$st');
      if (mounted) setState(() => _error = e);
    }
  }

  static Future<_Boot> _load() async {
    final settings = await SettingsController.load();
    final db = await AppDatabase.open();
    final store = DataStore(FinanceRepository(db));
    await store.init();
    // Create recurring transactions that came due while the app was closed.
    unawaited(store.processRecurring());
    return _Boot(settings, store);
  }

  @override
  void dispose() {
    _intro.dispose();
    _exit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final boot = _boot;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (boot != null)
            AnimatedBuilder(
              animation: _exit,
              // The app stays fully opaque underneath while the splash fades
              // away on top, so no frame ever shows the empty (black) window.
              // It only settles from a slight zoom for a sense of depth.
              builder: (context, child) {
                final t = Curves.easeOutCubic.transform(_exit.value);
                return Transform.scale(scale: 1.06 - 0.06 * t, child: child);
              },
              child: MultiProvider(
                providers: [
                  ChangeNotifierProvider.value(value: boot.settings),
                  ChangeNotifierProvider.value(value: boot.store),
                ],
                child: const PocketlyApp(),
              ),
            ),
          if (!_splashGone)
            IgnorePointer(
              ignoring: boot != null,
              child: _Splash(intro: _intro, exit: _exit, error: _error),
            ),
        ],
      ),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash({required this.intro, required this.exit, this.error});

  final Animation<double> intro;
  final Animation<double> exit;
  final Object? error;

  static double _seg(double t, double a, double b) =>
      ((t - a) / (b - a)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: AnimatedBuilder(
        animation: Listenable.merge([intro, exit]),
        builder: (context, _) {
          final t = intro.value;
          final out = Curves.easeInCubic.transform(exit.value);
          final title = Curves.easeOutCubic.transform(_seg(t, 0.55, 0.85));
          final tagline = Curves.easeOutCubic.transform(_seg(t, 0.7, 1.0));
          final glow = Curves.easeOut.transform(_seg(t, 0.1, 0.9));

          return Opacity(
            opacity: 1 - out,
            child: Container(
              // Same color as the native splash, so the hand-over is invisible.
              color: BrandColors.indigo,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Soft violet glow that blooms behind the logo.
                  Positioned.fill(
                    child: Opacity(
                      opacity: glow,
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            radius: 0.9,
                            colors: [Color(0xFF7C3AED), BrandColors.indigo],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Logo, centred exactly where the native splash would be.
                  Transform.scale(
                    scale: 1 + 0.25 * out,
                    child: SizedBox(
                      width: 130,
                      height:
                          130 *
                          LogoMarkPainter.designSize.height /
                          LogoMarkPainter.designSize.width,
                      child: CustomPaint(painter: LogoMarkPainter(progress: t)),
                    ),
                  ),
                  Align(
                    alignment: const Alignment(0, 0.32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Transform.translate(
                          offset: Offset(0, 16 * (1 - title)),
                          child: Opacity(
                            opacity: title,
                            child: const Text(
                              'Pocketly',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 34,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.5,
                                decoration: TextDecoration.none,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Opacity(
                          opacity: tagline,
                          child: Text(
                            error == null
                                ? 'Track  ·  Save  ·  Grow'
                                : 'Something went wrong while starting.\n$error',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.8),
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 1.5,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
