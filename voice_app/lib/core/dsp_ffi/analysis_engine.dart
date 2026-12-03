import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:voicedsp_ffi/voicedsp_ffi.dart';

/// One joined analysis frame (10 ms hop). Formants are NaN when unvoiced or
/// not found.
class AnalysisFrame {
  const AnalysisFrame({
    required this.t,
    required this.f0Hz,
    required this.voicedProb,
    required this.f1,
    required this.f2,
    required this.f3,
  });

  final double t;
  final double f0Hz;
  final double voicedProb;
  final double f1, f2, f3;

  bool get voiced => f0Hz > 0;

  static const _fields = 6;
}

/// Turns audio into analysis frames. Abstract so widget tests can fake it.
abstract class VoiceAnalyzer {
  Stream<List<AnalysisFrame>> get frames;
  void add(Float32List samples);
  Future<void> dispose();
}

typedef VoiceAnalyzerFactory = Future<VoiceAnalyzer> Function({
  required int sampleRate,
  required double maxFormantHz,
});

/// Runs pitch + formant tracking on a long-lived background isolate so the
/// UI thread never does DSP work.
class IsolateVoiceAnalyzer implements VoiceAnalyzer {
  IsolateVoiceAnalyzer._(
    this._isolate,
    this._toWorker,
    this._fromWorker,
    this._controller,
  );

  final Isolate _isolate;
  final SendPort _toWorker;
  final ReceivePort _fromWorker;
  final StreamController<List<AnalysisFrame>> _controller;
  bool _disposed = false;

  static Future<VoiceAnalyzer> spawn({
    required int sampleRate,
    required double maxFormantHz,
    String? libraryPath,
  }) async {
    final fromWorker = ReceivePort();
    final controller = StreamController<List<AnalysisFrame>>.broadcast();
    final ready = Completer<SendPort>();
    fromWorker.listen((msg) {
      if (msg is SendPort) {
        ready.complete(msg);
      } else if (msg is TransferableTypedData) {
        controller.add(_decode(msg.materialize().asFloat64List()));
      } else if (msg is String) {
        controller.addError(StateError(msg));
      }
    });
    final isolate = await Isolate.spawn(
      _worker,
      _WorkerArgs(
        fromWorker.sendPort,
        sampleRate,
        maxFormantHz,
        libraryPath ?? voiceDspLibraryPathOverride,
      ),
      debugName: 'voice-analysis',
    );
    final toWorker = await ready.future;
    return IsolateVoiceAnalyzer._(isolate, toWorker, fromWorker, controller);
  }

  @override
  Stream<List<AnalysisFrame>> get frames => _controller.stream;

  @override
  void add(Float32List samples) {
    if (_disposed || samples.isEmpty) return;
    _toWorker.send(TransferableTypedData.fromList([samples]));
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _toWorker.send(null); // asks the worker to free native memory and exit
    await Future<void>.delayed(const Duration(milliseconds: 50));
    _isolate.kill(priority: Isolate.beforeNextEvent);
    _fromWorker.close();
    // Don't await: a broadcast controller's close() can wait indefinitely
    // when no listener is left.
    unawaited(_controller.close());
  }

  static List<AnalysisFrame> _decode(Float64List d) => [
    for (
      var i = 0;
      i + AnalysisFrame._fields <= d.length;
      i += AnalysisFrame._fields
    )
      AnalysisFrame(
        t: d[i],
        f0Hz: d[i + 1],
        voicedProb: d[i + 2],
        f1: d[i + 3],
        f2: d[i + 4],
        f3: d[i + 5],
      ),
  ];
}

class _WorkerArgs {
  const _WorkerArgs(
    this.reply,
    this.sampleRate,
    this.maxFormantHz,
    this.libraryPath,
  );
  final SendPort reply;
  final int sampleRate;
  final double maxFormantHz;
  final String? libraryPath;
}

void _worker(_WorkerArgs args) {
  if (args.libraryPath != null) voiceDspLibraryPathOverride = args.libraryPath;
  final PitchTracker pitch;
  final FormantTracker formants;
  try {
    pitch = PitchTracker(sampleRate: args.sampleRate, lagFrames: 10);
    formants = FormantTracker(
      sampleRate: args.sampleRate,
      maxFormantHz: args.maxFormantHz,
    );
  } catch (e) {
    args.reply.send('voice analysis could not start: $e');
    return;
  }
  // Formant frames arrive before pitch frames (pitch waits 100 ms for its
  // decoder); keep them by frame index until the matching pitch frame.
  final pending = <int, FormantFrame>{};
  final inbox = ReceivePort();
  args.reply.send(inbox.sendPort);
  inbox.listen((msg) {
    if (msg == null) {
      pitch.dispose();
      formants.dispose();
      inbox.close();
      return;
    }
    final samples = (msg as TransferableTypedData)
        .materialize()
        .asFloat32List();
    for (final f in formants.process(samples)) {
      pending[(f.t * 100).round()] = f;
    }
    final pf = pitch.process(samples);
    if (pf.isEmpty) return;
    final out = Float64List(pf.length * AnalysisFrame._fields);
    var o = 0;
    for (final p in pf) {
      final idx = (p.t * 100).round();
      final fm = pending.remove(idx);
      final voiced = p.f0Hz > 0;
      out[o++] = p.t;
      out[o++] = p.f0Hz;
      out[o++] = p.voicedProb;
      for (var k = 0; k < 3; k++) {
        out[o++] = (voiced && fm != null) ? fm.f[k] : double.nan;
      }
      pending.removeWhere((key, _) => key < idx);
    }
    args.reply.send(TransferableTypedData.fromList([out]));
  });
}
