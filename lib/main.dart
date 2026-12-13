import 'package:flutter/material.dart';

import 'ui/startup.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // StartupApp plays the logo animation while settings and the database
  // load, then reveals the app.
  runApp(const StartupApp());
}
