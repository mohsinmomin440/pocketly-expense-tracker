import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Brand colors of the Pocketly logo.
class BrandColors {
  BrandColors._();
  static const indigo = Color(0xFF4F46E5);
  static const violet = Color(0xFF7C3AED);
  static const mint = Color(0xFF34D399);
  static const lavender = Color(0xFFC7D2FE);
}

/// The logo mark: a wallet with a card sliding out and a rising trend arrow.
///
/// All geometry lives in a 660 × 540 design box. [progress] animates the
/// mark (0 = empty, 1 = finished) and is used by the startup animation; the
/// launcher icon and splash images are rendered from the same code with
/// progress = 1 (see tool/render_brand_assets_test.dart).
class LogoMarkPainter extends CustomPainter {
  const LogoMarkPainter({this.progress = 1});

  final double progress;

  static const designSize = Size(660, 540);

  static double _seg(double t, double a, double b) =>
      ((t - a) / (b - a)).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(
      size.width / designSize.width,
      size.height / designSize.height,
    );
    canvas.save();
    canvas.translate(
      (size.width - designSize.width * scale) / 2,
      (size.height - designSize.height * scale) / 2,
    );
    canvas.scale(scale);
    paintMark(canvas, progress);
    canvas.restore();
  }

  /// Paints in design units (660 × 540).
  static void paintMark(Canvas canvas, double t) {
    final wallet = Curves.easeOutBack.transform(_seg(t, 0.0, 0.35));
    final card = Curves.easeOutCubic.transform(_seg(t, 0.25, 0.6));
    final line = Curves.easeInOut.transform(_seg(t, 0.45, 0.85));
    final arrow = Curves.easeOutBack.transform(_seg(t, 0.8, 1.0));

    // Card (drawn first so it hides behind the wallet while sliding up).
    if (card > 0) {
      final dy = (1 - card) * 170;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(90, 0 + dy, 534, 200 + dy),
          const Radius.circular(40),
        ),
        Paint()..color = BrandColors.mint,
      );
      // Card stripe.
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(140, 50 + dy, 330, 82 + dy),
          const Radius.circular(16),
        ),
        Paint()..color = Colors.white.withValues(alpha: 0.7),
      );
    }

    // Wallet body, popping in from its centre.
    if (wallet > 0) {
      canvas.save();
      const c = Offset(312, 325);
      canvas.translate(c.dx, c.dy);
      canvas.scale(wallet);
      canvas.translate(-c.dx, -c.dy);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTRB(0, 110, 624, 540),
          const Radius.circular(96),
        ),
        Paint()..color = Colors.white,
      );
      // Clasp.
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTRB(460, 250, 660, 400),
          const Radius.circular(56),
        ),
        Paint()..color = BrandColors.lavender,
      );
      canvas.drawCircle(
        const Offset(530, 325),
        28,
        Paint()..color = BrandColors.indigo,
      );
      canvas.restore();
    }

    // Rising trend line, drawn progressively.
    if (line > 0) {
      final path = Path()
        ..moveTo(80, 450)
        ..lineTo(185, 355)
        ..lineTo(265, 410)
        ..lineTo(392, 282);
      final metric = path.computeMetrics().first;
      canvas.drawPath(
        metric.extractPath(0, metric.length * line),
        Paint()
          ..color = BrandColors.indigo
          ..style = PaintingStyle.stroke
          ..strokeWidth = 46
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // Arrow head.
    if (arrow > 0) {
      canvas.save();
      const tip = Offset(392, 282);
      canvas.translate(tip.dx, tip.dy);
      canvas.rotate(-math.pi / 4);
      canvas.scale(arrow);
      final head = Path()
        ..moveTo(62, 0)
        ..lineTo(-22, -58)
        ..lineTo(-22, 58)
        ..close();
      canvas.drawPath(
        head,
        Paint()
          ..color = BrandColors.indigo
          ..style = PaintingStyle.fill
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.drawPath(
        head,
        Paint()
          ..color = BrandColors.indigo
          ..style = PaintingStyle.stroke
          ..strokeWidth = 18
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(LogoMarkPainter old) => old.progress != progress;
}

/// Full app icon: gradient tile + mark. Used for small in-app logos.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 64});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.24),
        gradient: brandGradient,
      ),
      padding: EdgeInsets.all(size * 0.2),
      child: const CustomPaint(painter: LogoMarkPainter()),
    );
  }
}

const brandGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [BrandColors.indigo, BrandColors.violet],
);

/// Paints the full square icon (no rounded corners; launchers mask it).
void paintAppIcon(
  Canvas canvas,
  double size, {
  bool background = true,
  double markFraction = 0.62,
}) {
  if (background) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size, size),
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(size, size), const [
          BrandColors.indigo,
          BrandColors.violet,
        ]),
    );
    // Soft highlight for depth.
    canvas.drawCircle(
      Offset(size * 0.2, size * 0.1),
      size * 0.7,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(size * 0.2, size * 0.1),
          size * 0.7,
          [
            Colors.white.withValues(alpha: 0.18),
            Colors.white.withValues(alpha: 0),
          ],
        ),
    );
  }
  final w = size * markFraction;
  final h =
      w * LogoMarkPainter.designSize.height / LogoMarkPainter.designSize.width;
  canvas.save();
  // Optical centring: the card sits on top, so nudge the mark down slightly.
  canvas.translate((size - w) / 2, (size - h) / 2 + size * 0.02);
  const LogoMarkPainter().paint(canvas, Size(w, h));
  canvas.restore();
}
