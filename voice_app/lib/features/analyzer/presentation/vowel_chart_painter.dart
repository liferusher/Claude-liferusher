import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../domain/frame_history.dart';

/// F1/F2 vowel chart in the phonetic orientation: F2 high on the left, F1
/// high at the bottom (log axes). Shows the median of the last 250 ms.
class VowelChartPainter extends CustomPainter {
  VowelChartPainter({
    required this.history,
    required this.dotColor,
    required this.frameColor,
    required this.labelStyle,
  }) : super(repaint: history);

  final FrameHistory history;
  final Color dotColor, frameColor;
  final TextStyle labelStyle;

  static const f1Range = (min: 200.0, max: 1100.0);
  static const f2Range = (min: 600.0, max: 3200.0);

  /// Reference corners (approximate adult averages) for orientation.
  static const landmarks = {
    'i': (f1: 390.0, f2: 2540.0),
    'a': (f1: 850.0, f2: 1440.0),
    'u': (f1: 420.0, f2: 1050.0),
  };

  static double _norm(double v, double lo, double hi) =>
      ((math.log(v) - math.log(lo)) / (math.log(hi) - math.log(lo))).clamp(
        0.0,
        1.0,
      );

  Offset _point(double f1, double f2, Size s) => Offset(
    s.width * (1 - _norm(f2, f2Range.min, f2Range.max)),
    s.height * _norm(f1, f1Range.min, f1Range.max),
  );

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(16)),
      Paint()
        ..color = frameColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    for (final e in landmarks.entries) {
      final p = _point(e.value.f1, e.value.f2, size);
      final tp = TextPainter(
        text: TextSpan(text: e.key, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
    }
    final fm = history.recentFormants();
    if (fm == null) return;
    final p = _point(fm.f1, fm.f2, size);
    canvas.drawCircle(p, 16, Paint()..color = dotColor.withValues(alpha: 0.25));
    canvas.drawCircle(p, 8, Paint()..color = dotColor);
  }

  @override
  bool shouldRepaint(VowelChartPainter old) =>
      old.dotColor != dotColor || old.history != history;
}
