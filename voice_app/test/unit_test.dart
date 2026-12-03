import 'package:flutter_test/flutter_test.dart';
import 'package:voice_app/core/dsp_ffi/analysis_engine.dart';
import 'package:voice_app/core/util/note.dart';
import 'package:voice_app/features/analyzer/domain/frame_history.dart';
import 'package:voice_app/features/analyzer/domain/target_band.dart';

AnalysisFrame frame(double t, double f0, {double f1 = 500, double f2 = 1800}) =>
    AnalysisFrame(t: t, f0Hz: f0, voicedProb: 0.9, f1: f1, f2: f2, f3: 2800);

void main() {
  test('note names match the native implementation', () {
    expect(noteName(440), 'A4');
    expect(noteName(196), 'G3');
    expect(noteName(261.63), 'C4');
    expect(noteName(138.59), 'C#3');
    expect(noteName(0), isNull);
  });

  test('band position', () {
    expect(positionIn(TargetBand.higher, 150), BandPosition.below);
    expect(positionIn(TargetBand.higher, 200), BandPosition.inside);
    expect(positionIn(TargetBand.higher, 300), BandPosition.above);
    expect(positionIn(TargetBand.off, 200), isNull);
  });

  test('history keeps only the last 8 seconds', () {
    final h = FrameHistory();
    h.addAll([for (var i = 0; i < 1000; i++) frame(i * 0.01, 200)]);
    expect(h.frames.first.t, greaterThanOrEqualTo(9.99 - 8.0 - 1e-9));
    expect(h.latestTime, closeTo(9.99, 1e-9));
  });

  test('latest voiced pitch expires after 300 ms of silence', () {
    final h = FrameHistory()..addAll([frame(1.0, 210)]);
    expect(h.latestVoiced()?.f0Hz, 210);
    h.addAll([for (var i = 1; i <= 40; i++) frame(1.0 + i * 0.01, 0)]);
    expect(h.latestVoiced(), isNull);
  });

  test('recent formants are a median over voiced frames', () {
    final h = FrameHistory()
      ..addAll([
        frame(0.00, 200, f1: 480, f2: 1700),
        frame(0.01, 200, f1: 500, f2: 1800),
        frame(0.02, 200, f1: 900, f2: 3000), // outlier
        frame(0.03, 200, f1: 510, f2: 1810),
        frame(0.04, 0, f1: double.nan, f2: double.nan),
      ]);
    final fm = h.recentFormants()!;
    expect(fm.f1, 510);
    expect(fm.f2, 1810);
  });
}
