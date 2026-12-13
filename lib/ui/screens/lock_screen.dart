import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:provider/provider.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../state/settings_controller.dart';
import '../widgets/app_logo.dart';

const kPinLength = 4;

class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.onUnlocked});
  final VoidCallback onUnlocked;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  String _pin = '';
  bool _error = false;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _startTickerIfLocked();
    if (context.read<SettingsController>().biometricUnlock) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _biometric());
    }
  }

  Future<void> _biometric() async {
    try {
      final ok = await LocalAuthentication().authenticate(
        localizedReason: context.tr('Unlock Pocketly'),
        persistAcrossBackgrounding: true,
      );
      if (ok && mounted) _unlock();
    } catch (_) {
      // Fall back to PIN.
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  SettingsController get _settings => context.read<SettingsController>();

  /// Repaints once a second while locked out, so the countdown is live.
  void _startTickerIfLocked() {
    _ticker?.cancel();
    if (_settings.pinLockRemaining == null) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_settings.pinLockRemaining == null) t.cancel();
      if (mounted) setState(() {});
    });
  }

  void _unlock() {
    _settings.resetPinFailures();
    widget.onUnlocked();
  }

  Future<void> _input(String d) async {
    if (_settings.pinLockRemaining != null) return;
    if (_pin.length >= kPinLength) return;
    setState(() {
      _error = false;
      _pin += d;
    });
    if (_pin.length == kPinLength) {
      if (_settings.verifyPasscode(_pin)) {
        _unlock();
      } else {
        HapticFeedback.heavyImpact();
        await _settings.recordPinFailure();
        if (!mounted) return;
        setState(() {
          _error = true;
          _pin = '';
        });
        _startTickerIfLocked();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bio = context.read<SettingsController>().biometricUnlock;
    final left = _settings.pinLockRemaining;
    final wait = left == null ? 0 : left.inSeconds + 1;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const Spacer(),
            const AppLogo(size: 76),
            const SizedBox(height: 16),
            Text(
              context.tr('Enter passcode'),
              style: context.text.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 24),
            PinDots(length: _pin.length, error: _error),
            const SizedBox(height: 12),
            SizedBox(
              height: 20,
              child: Text(
                left != null
                    ? context.tr(
                        'Too many attempts. Try again in {s} seconds.',
                        {'s': '$wait'},
                      )
                    : _error
                    ? context.tr('Wrong passcode')
                    : '',
                style: TextStyle(color: context.colors.error),
              ),
            ),
            const Spacer(),
            PinPad(
              onDigit: _input,
              onBackspace: () => setState(
                () => _pin = _pin.isEmpty
                    ? ''
                    : _pin.substring(0, _pin.length - 1),
              ),
              extra: bio
                  ? IconButton(
                      iconSize: 32,
                      onPressed: _biometric,
                      icon: const Icon(Icons.fingerprint_rounded),
                    )
                  : null,
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

/// Two-step passcode creation. Pops `true` when saved.
class PasscodeSetupScreen extends StatefulWidget {
  const PasscodeSetupScreen({super.key});

  @override
  State<PasscodeSetupScreen> createState() => _PasscodeSetupScreenState();
}

class _PasscodeSetupScreenState extends State<PasscodeSetupScreen> {
  String _first = '';
  String _pin = '';
  bool _error = false;

  void _input(String d) async {
    if (_pin.length >= kPinLength) return;
    setState(() {
      _pin += d;
      _error = false;
    });
    if (_pin.length < kPinLength) return;
    if (_first.isEmpty) {
      setState(() {
        _first = _pin;
        _pin = '';
      });
    } else if (_pin == _first) {
      await context.read<SettingsController>().setPasscode(_pin);
      if (mounted) Navigator.pop(context, true);
    } else {
      HapticFeedback.heavyImpact();
      setState(() {
        _error = true;
        _first = '';
        _pin = '';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Column(
          children: [
            const Spacer(),
            Text(
              context.tr(
                _first.isEmpty ? 'Create a passcode' : 'Confirm passcode',
              ),
              style: context.text.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 24),
            PinDots(length: _pin.length, error: _error),
            const SizedBox(height: 12),
            SizedBox(
              height: 20,
              child: Text(
                _error ? context.tr('Passcodes did not match') : '',
                style: TextStyle(color: context.colors.error),
              ),
            ),
            const Spacer(),
            PinPad(
              onDigit: _input,
              onBackspace: () => setState(
                () => _pin = _pin.isEmpty
                    ? ''
                    : _pin.substring(0, _pin.length - 1),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class PinDots extends StatelessWidget {
  const PinDots({super.key, required this.length, this.error = false});
  final int length;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final c = error ? context.colors.error : context.colors.primary;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < kPinLength; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            margin: const EdgeInsets.symmetric(horizontal: 10),
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < length ? c : Colors.transparent,
              border: Border.all(color: c, width: 2),
            ),
          ),
      ],
    );
  }
}

class PinPad extends StatelessWidget {
  const PinPad({
    super.key,
    required this.onDigit,
    required this.onBackspace,
    this.extra,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    Widget key(String d) => _PadKey(
      onTap: () {
        HapticFeedback.selectionClick();
        onDigit(d);
      },
      child: Text(
        d,
        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w500),
      ),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: Column(
        children: [
          for (final row in const [
            ['1', '2', '3'],
            ['4', '5', '6'],
            ['7', '8', '9'],
          ])
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [for (final d in row) key(d)],
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              // Same footprint as a key (72 + 2 × 6 padding) to keep columns aligned.
              SizedBox(width: 84, height: 84, child: Center(child: extra)),
              key('0'),
              _PadKey(
                onTap: onBackspace,
                child: const Icon(Icons.backspace_outlined),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PadKey extends StatelessWidget {
  const _PadKey({required this.onTap, required this.child});
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Material(
        color: context.colors.surfaceContainerHighest.withValues(alpha: 0.6),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 72, height: 72, child: Center(child: child)),
        ),
      ),
    );
  }
}
