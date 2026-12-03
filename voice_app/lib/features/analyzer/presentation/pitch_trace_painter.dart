import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../domain/frame_history.dart';
import '../domain/target_band.dart';

/// Scrolling pitch trace on a log-frequency (semitone) axis with the target
/// band behind it. Repaints from [history] without widget rebuilds.
class PitchTracePainter extends CustomPainter {
  PitchTracePainter({
    required this.history,
    required this.band,
    required this.lineColor,
    required this.bandColor,
    required this.gridColor,
    required this.labelStyle,
    this.minHz = 60,
    this.maxHz = 400,
  }) : super(repaint: history);

  final FrameHistory history;
  final TargetBand band;
  final Color lineColor, bandColor, gridColor;
  final TextStyle labelStyle;
  final double minHz, maxHz;

  static const gridHz = [80.0, 100.0, 150.0, 200.0, 250.0, 300.0];
  static const labelWidth = 34.0;

  double yFor(double hz, double height) {
    final lo = math.log(minHz), hi = math.log(maxHz);
    final v = (math.log(hz.clamp(minHz, maxHz)) - lo) / (hi - lo);
    return height * (1 - v);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final plotLeft = labelWidth;
    final w = size.width - plotLeft;
    final h = size.height;

    if (band.hasRange) {
      final top = yFor(band.highHz!, h), bottom = yFor(band.lowHz!, h);
      canvas.drawRRect(
        RRect.fromLTRBR(
          plotLeft,
          top,
          size.width,
          bottom,
          const Radius.circular(10),
        ),
        Paint()..color = bandColor,
      );
    }

    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final hz in gridHz) {
      final y = yFor(hz, h);
      canvas.drawLine(Offset(plotLeft, y), Offset(size.width, y), grid);
      final tp = TextPainter(
        text: TextSpan(text: hz.toStringAsFixed(0), style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(0, y - tp.height / 2));
    }

    final frames = history.frames;
    if (frames.isEmpty) return;
    final secs = history.window.inMilliseconds / 1000.0;
    final tEnd = history.latestTime;
    final line = Paint()
      ..color = lineColor
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final path = Path();
    var drawing = false;
    double? prevHz;
    for (final f in frames) {
      final x = plotLeft + w * (1 - (tEnd - f.t) / secs);
      // break the line on unvoiced frames and on jumps > 5 semitones
      final jump =
          prevHz != null &&
          f.voiced &&
          (12 * math.log(f.f0Hz / prevHz) / math.ln2).abs() > 5;
      if (!f.voiced || jump) {
        drawing = false;
        prevHz = f.voiced ? f.f0Hz : null;
        if (!f.voiced) continue;
      }
      final y = yFor(f.f0Hz, h);
      if (drawing) {
        path.lineTo(x, y);
      } else {
        path.moveTo(x, y);
        drawing = true;
      }
      prevHz = f.f0Hz;
    }
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(PitchTracePainter old) =>
      old.band != band ||
      old.lineColor != lineColor ||
      old.bandColor != bandColor ||
      old.history != history;
}
