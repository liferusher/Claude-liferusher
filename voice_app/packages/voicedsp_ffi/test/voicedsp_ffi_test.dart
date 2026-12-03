import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:voicedsp_ffi/voicedsp_ffi.dart';

/// Host tests: need build/dsp/libvoicedsp.so (cmake build, see README).
void main() {
  const sr = 44100;
  final lib = File('../../../build/dsp/libvoicedsp.so').absolute.path;

  setUpAll(() {
    if (!File(lib).existsSync()) {
      fail(
        'Build the native library first: cmake -S voice_app/native/dsp '
        '-B build/dsp && cmake --build build/dsp',
      );
    }
    voiceDspLibraryPathOverride = lib;
  });

  Float32List tone(double f0, double secs) {
    final n = (secs * sr).round();
    final x = Float32List(n);
    for (var i = 0; i < n; i++) {
      var s = 0.0;
      for (var k = 1; k <= 20; k++) {
        s += math.sin(2 * math.pi * k * f0 * i / sr) / k;
      }
      x[i] = 0.25 * s;
    }
    return x;
  }

  test('live pitch tracking of a 196 Hz tone in 512-sample chunks', () {
    final tracker = PitchTracker(sampleRate: sr);
    addTearDown(tracker.dispose);
    final x = tone(196, 1.0);
    final frames = <PitchFrame>[];
    for (var i = 0; i < x.length; i += 512) {
      frames.addAll(
        tracker.process(
          Float32List.sublistView(x, i, math.min(i + 512, x.length)),
        ),
      );
    }
    frames.addAll(tracker.flush());
    expect(frames.length, greaterThan(90));
    final steady = frames.where((f) => f.t > 0.1 && f.t < 0.9).toList();
    expect(steady.every((f) => f.voiced), isTrue);
    for (final f in steady) {
      expect((f.f0Hz / 196 - 1).abs(), lessThan(0.01));
    }
    // frames are 10 ms apart and in order
    for (var i = 1; i < frames.length; i++) {
      expect(frames[i].t - frames[i - 1].t, closeTo(0.01, 1e-6));
    }
  });

  test('formant tracker returns F1..F3 or NaN, never garbage', () {
    final tracker = FormantTracker(sampleRate: sr);
    addTearDown(tracker.dispose);
    final frames = [...tracker.process(tone(150, 0.5)), ...tracker.flush()];
    expect(frames, isNotEmpty);
    for (final f in frames) {
      expect(f.f.length, vdNFormants);
      for (final v in f.f) {
        expect(v.isNaN || (v > 50 && v < 5500), isTrue);
      }
    }
  });

  test('note names', () {
    expect(noteFor(440)!.name, 'A4');
    expect(noteFor(196)!.name, 'G3');
    expect(noteFor(0), isNull);
    expect(semitones(200, 100), closeTo(12, 1e-9));
  });

  test('use after dispose throws', () {
    final t = PitchTracker(sampleRate: sr)..dispose();
    expect(() => t.process(Float32List(10)), throwsStateError);
  });
}
