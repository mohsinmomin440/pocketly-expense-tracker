import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ui/startup.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Pocketly's own MIT license appears first on the open-source licenses
  // page, above the licenses of the packages the app uses.
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'Pocketly',
    ], await rootBundle.loadString('LICENSE'));
  });
  // StartupApp plays the logo animation while settings and the database
  // load, then reveals the app.
  runApp(const StartupApp());
}
