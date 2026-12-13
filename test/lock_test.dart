import 'package:flutter_test/flutter_test.dart';
import 'package:pocketly/state/settings_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('PIN lockout escalates and survives a restart', () async {
    SharedPreferences.setMockInitialValues({});
    var s = await SettingsController.load();
    await s.setPasscode('1234');
    expect(s.verifyPasscode('1234'), isTrue);
    expect(s.verifyPasscode('0000'), isFalse);

    for (var i = 0; i < 4; i++) {
      await s.recordPinFailure();
    }
    expect(s.pinLockRemaining, isNull);
    await s.recordPinFailure(); // 5th
    expect(s.pinLockRemaining!.inSeconds, inInclusiveRange(28, 30));

    // "Restart": a fresh controller reads the saved remainder.
    s = await SettingsController.load();
    expect(s.pinLockRemaining!.inSeconds, inInclusiveRange(28, 30));

    for (var i = 0; i < 5; i++) {
      await s.recordPinFailure(); // 10th
    }
    expect(s.pinLockRemaining!.inSeconds, inInclusiveRange(58, 60));

    await s.resetPinFailures();
    expect(s.pinLockRemaining, isNull);
  });

  test('PIN lockout stores a remainder, not a wall-clock deadline', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await SettingsController.load();
    for (var i = 0; i < 5; i++) {
      await s.recordPinFailure();
    }
    final prefs = await SharedPreferences.getInstance();
    // A duration (~30 000 ms), so moving the system clock changes nothing.
    expect(prefs.getInt('pinLockRemainingMs'), inInclusiveRange(29000, 30000));
    expect(prefs.containsKey('pinLockedUntil'), isFalse);
  });
}
