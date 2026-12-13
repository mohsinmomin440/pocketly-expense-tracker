// Renders the launcher icon & splash PNGs from the logo painter.
//
//   flutter test tool/render_brand_assets_test.dart
//   dart run flutter_launcher_icons
//   dart run flutter_native_splash:create
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocketly/ui/widgets/app_logo.dart';

Future<void> _save(String path, int w, int h, void Function(Canvas) draw) async {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder));
  final image = await recorder.endRecording().toImage(w, h);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File(path)..createSync(recursive: true);
  file.writeAsBytesSync(bytes!.buffer.asUint8List());
}

void _mark(Canvas c, double canvasSize, double markWidth) {
  final h = markWidth *
      LogoMarkPainter.designSize.height /
      LogoMarkPainter.designSize.width;
  c.save();
  c.translate((canvasSize - markWidth) / 2, (canvasSize - h) / 2);
  const LogoMarkPainter().paint(c, Size(markWidth, h));
  c.restore();
}

void main() {
  testWidgets('render brand assets', (tester) async {
    await tester.runAsync(() async {
      const dir = 'assets/brand';
      // iOS + legacy Android icon (square; the OS applies the mask).
      await _save('$dir/icon.png', 1024, 1024, (c) => paintAppIcon(c, 1024));
      // Android adaptive icon layers. The foreground mark (after the 16 % inset) stays inside the
      // 66 % safe zone so no launcher mask (circle, squircle…) clips it.
      await _save('$dir/icon_background.png', 1024, 1024,
          (c) => paintAppIcon(c, 1024, markFraction: 0));
      await _save('$dir/icon_foreground.png', 1024, 1024,
          // flutter_launcher_icons insets this layer by 16 %, hence the larger mark.
          (c) => _mark(c, 1024, 1024 * 0.64));
      // The native splash is plain brand color; the Flutter startup screen
      // then builds the logo on top of it. Android 12+ always shows an icon
      // on its system splash, so give it a transparent one.
      await _save('$dir/splash_blank.png', 1152, 1152, (_) {});
    });
  });
}
