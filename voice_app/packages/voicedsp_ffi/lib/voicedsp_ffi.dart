/// Dart wrapper around the voicedsp C library (pitch + formant analysis).
///
/// Native buffers are allocated once per tracker and reused for every
/// [PitchTracker.process] call; always call [dispose] when done.
library;

import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'src/bindings.dart';

export 'src/bindings.dart' show vdNFormants;

/// Overrides where the library is loaded from (host tests on Linux/macOS).
/// Set before the first tracker is created.
String? voiceDspLibraryPathOverride;

VoiceDspBindings? _bindings;

VoiceDspBindings get _b => _bindings ??= VoiceDspBindings(_open());

DynamicLibrary _open() {
  final override =
      voiceDspLibraryPathOverride ?? Platform.environment['VOICEDSP_LIB'];
  if (override != null) return DynamicLibrary.open(override);
  if (Platform.isAndroid || Platform.isLinux) {
    return DynamicLibrary.open('libvoicedsp.so');
  }
  if (Platform.isIOS || Platform.isMacOS) return DynamicLibrary.process();
  throw UnsupportedError('voicedsp: unsupported platform');
}

/// One analysed pitch frame. [f0Hz] is 0 when unvoiced.
class PitchFrame {
  const PitchFrame(this.t, this.f0Hz, this.voicedProb);
  final double t;
  final double f0Hz;
  final double voicedProb;
  bool get voiced => f0Hz > 0;
}

/// One formant frame: F1..F3 and bandwidths in Hz, NaN when not found.
class FormantFrame {
  const FormantFrame(this.t, this.f, this.bw);
  final double t;
  final List<double> f;
  final List<double> bw;
}

/// pYIN pitch tracker. [lagFrames] = frames of look-ahead before a frame is
/// committed (10 = 100 ms, good for live display).
class PitchTracker {
  PitchTracker({
    required this.sampleRate,
    this.fminHz = 50,
    this.fmaxHz = 600,
    this.lagFrames = 10,
    this.maxChunk = 8192,
  }) {
    _h = _b.pitchCreate(sampleRate, fminHz, fmaxHz, lagFrames);
    if (_h == nullptr) throw ArgumentError('invalid pitch tracker settings');
    _in = calloc<Float>(maxChunk);
    _outCap = maxChunk ~/ (sampleRate ~/ 100) + 16;
    _out = calloc<vd_pitch_frame>(_outCap);
  }

  final int sampleRate;
  final double fminHz, fmaxHz;
  final int lagFrames, maxChunk;
  late final Pointer<vd_pitch> _h;
  late final Pointer<Float> _in;
  late final Pointer<vd_pitch_frame> _out;
  late final int _outCap;
  bool _disposed = false;

  /// Feeds samples (any length; split internally) and returns new frames.
  List<PitchFrame> process(Float32List samples) {
    _check();
    final result = <PitchFrame>[];
    for (var off = 0; off < samples.length; off += maxChunk) {
      final n = (samples.length - off).clamp(0, maxChunk);
      _in.asTypedList(maxChunk).setRange(0, n, samples, off);
      final m = _b.pitchProcess(_h, _in, n, _out, _outCap);
      _collect(m, result);
    }
    return result;
  }

  /// Emits all pending frames (end of a recording).
  List<PitchFrame> flush() {
    _check();
    final result = <PitchFrame>[];
    int m;
    do {
      m = _b.pitchFlush(_h, _out, _outCap);
      _collect(m, result);
    } while (m == _outCap);
    return result;
  }

  void reset() {
    _check();
    _b.pitchReset(_h);
  }

  void _collect(int m, List<PitchFrame> into) {
    for (var i = 0; i < m; i++) {
      final f = _out[i];
      into.add(PitchFrame(f.t, f.f0_hz, f.voiced_prob));
    }
  }

  void _check() {
    if (_disposed) throw StateError('PitchTracker used after dispose');
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _b.pitchDestroy(_h);
    calloc.free(_in);
    calloc.free(_out);
  }
}

/// Praat-style Burg formant tracker. [maxFormantHz]: 5000 for larger vocal
/// tracts, 5500 for smaller ones.
class FormantTracker {
  FormantTracker({
    required this.sampleRate,
    this.maxFormantHz = 5500,
    this.maxChunk = 8192,
  }) {
    _h = _b.formantCreate(sampleRate, maxFormantHz);
    if (_h == nullptr) throw ArgumentError('invalid formant tracker settings');
    _in = calloc<Float>(maxChunk);
    _outCap = maxChunk ~/ (sampleRate ~/ 100) + 16;
    _out = calloc<vd_formant_frame>(_outCap);
  }

  final int sampleRate;
  final double maxFormantHz;
  final int maxChunk;
  late final Pointer<vd_formant> _h;
  late final Pointer<Float> _in;
  late final Pointer<vd_formant_frame> _out;
  late final int _outCap;
  bool _disposed = false;

  List<FormantFrame> process(Float32List samples) {
    _check();
    final result = <FormantFrame>[];
    for (var off = 0; off < samples.length; off += maxChunk) {
      final n = (samples.length - off).clamp(0, maxChunk);
      _in.asTypedList(maxChunk).setRange(0, n, samples, off);
      _collect(_b.formantProcess(_h, _in, n, _out, _outCap), result);
    }
    return result;
  }

  List<FormantFrame> flush() {
    _check();
    final result = <FormantFrame>[];
    int m;
    do {
      m = _b.formantFlush(_h, _out, _outCap);
      _collect(m, result);
    } while (m == _outCap);
    return result;
  }

  void reset() {
    _check();
    _b.formantReset(_h);
  }

  void _collect(int m, List<FormantFrame> into) {
    for (var i = 0; i < m; i++) {
      final f = _out[i];
      into.add(
        FormantFrame(
          f.t,
          List.generate(vdNFormants, (k) => f.f[k], growable: false),
          List.generate(vdNFormants, (k) => f.bw[k], growable: false),
        ),
      );
    }
  }

  void _check() {
    if (_disposed) throw StateError('FormantTracker used after dispose');
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _b.formantDestroy(_h);
    calloc.free(_in);
    calloc.free(_out);
  }
}

/// A musical note name for a frequency, e.g. (name: "A4", cents: 0).
({String name, double cents})? noteFor(double hz) {
  if (hz <= 0) return null;
  final name = calloc<Uint8>(8);
  final cents = calloc<Float>();
  try {
    if (_b.hzToNote(hz, name, cents) < 0) return null;
    final bytes = <int>[];
    for (var i = 0; i < 8 && name[i] != 0; i++) {
      bytes.add(name[i]);
    }
    return (name: String.fromCharCodes(bytes), cents: cents.value);
  } finally {
    calloc.free(name);
    calloc.free(cents);
  }
}

/// Semitones between [hz] and [refHz].
double semitones(double hz, double refHz) => _b.hzToSemitones(hz, refHz);
