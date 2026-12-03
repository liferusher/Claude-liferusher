import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:voice_app/core/dsp_ffi/analysis_engine.dart';

/// Runs the real background isolate + native library on the host.
/// Needs build/dsp/libvoicedsp.so (see repository README).
void main() {
  final lib = File('../build/dsp/libvoicedsp.so').absolute.path;

  test('isolate analyser tracks a 220 Hz vowel-like tone', () async {
    expect(
      File(lib).existsSync(),
      isTrue,
      reason: 'build the native lib first',
    );
    const sr = 44100;
    final analyzer = await IsolateVoiceAnalyzer.spawn(
      sampleRate: sr,
      maxFormantHz: 5500,
      libraryPath: lib,
    );
    final frames = <AnalysisFrame>[];
    final sub = analyzer.frames.listen(frames.addAll);

    final n = sr; // 1 s
    final x = Float32List(n);
    for (var i = 0; i < n; i++) {
      var s = 0.0;
      for (var k = 1; k <= 25; k++) {
        s += math.sin(2 * math.pi * k * 220 * i / sr) / k;
      }
      x[i] = 0.25 * s;
    }
    for (var i = 0; i < n; i += 1024) {
      analyzer.add(Float32List.sublistView(x, i, math.min(i + 1024, n)));
    }
    // wait for the worker to catch up
    for (var i = 0; i < 50 && frames.length < 85; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await sub.cancel();
    await analyzer.dispose();

    expect(frames.length, greaterThanOrEqualTo(85));
    final steady = frames.where((f) => f.t > 0.1 && f.t < 0.8);
    expect(steady, isNotEmpty);
    for (final f in steady) {
      expect(f.voiced, isTrue);
      expect((f.f0Hz / 220 - 1).abs(), lessThan(0.01));
    }
    // formants were joined onto voiced frames
    expect(
      steady.where((f) => !f.f1.isNaN).length,
      greaterThan(steady.length * 0.9),
    );
  });
}
