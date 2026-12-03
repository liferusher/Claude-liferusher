import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/audio/mic_source.dart';
import '../../../core/dsp_ffi/analysis_engine.dart';
import '../domain/frame_history.dart';
import '../domain/target_band.dart';

enum AnalyzerStatus { idle, starting, listening, denied, deniedForever, error }

class AnalyzerState {
  const AnalyzerState({
    this.status = AnalyzerStatus.idle,
    this.band = TargetBand.higher,
  });

  final AnalyzerStatus status;
  final TargetBand band;

  AnalyzerState copyWith({AnalyzerStatus? status, TargetBand? band}) =>
      AnalyzerState(status: status ?? this.status, band: band ?? this.band);
}

/// Asks for microphone permission. Abstract for tests.
abstract class MicPermission {
  Future<PermissionStatus> request();
  Future<void> openSettings();
}

class SystemMicPermission implements MicPermission {
  @override
  Future<PermissionStatus> request() => Permission.microphone.request();
  @override
  Future<void> openSettings() async => openAppSettings();
}

final micSourceProvider = Provider<MicSource>((ref) {
  final mic = RecordMicSource();
  ref.onDispose(mic.dispose);
  return mic;
});

final micPermissionProvider = Provider<MicPermission>(
  (ref) => SystemMicPermission(),
);

final voiceAnalyzerFactoryProvider = Provider<VoiceAnalyzerFactory>(
  (ref) =>
      ({required sampleRate, required maxFormantHz}) =>
          IsolateVoiceAnalyzer.spawn(
            sampleRate: sampleRate,
            maxFormantHz: maxFormantHz,
          ),
);

final frameHistoryProvider = Provider<FrameHistory>((ref) {
  final h = FrameHistory();
  ref.onDispose(h.dispose);
  return h;
});

final analyzerProvider = NotifierProvider<AnalyzerController, AnalyzerState>(
  AnalyzerController.new,
);

class AnalyzerController extends Notifier<AnalyzerState> {
  // Resources of the running session. Held in fields (not re-read from ref)
  // so teardown also works while the provider is being disposed.
  MicSource? _mic;
  VoiceAnalyzer? _analyzer;
  StreamSubscription<dynamic>? _audioSub, _framesSub;

  @override
  AnalyzerState build() {
    ref.onDispose(() => unawaited(_teardown()));
    return const AnalyzerState();
  }

  Future<void> start() async {
    if (state.status == AnalyzerStatus.listening ||
        state.status == AnalyzerStatus.starting) {
      return;
    }
    state = state.copyWith(status: AnalyzerStatus.starting);
    final permission = ref.read(micPermissionProvider);
    final mic = ref.read(micSourceProvider);
    final history = ref.read(frameHistoryProvider);
    final createAnalyzer = ref.read(voiceAnalyzerFactoryProvider);

    final perm = await permission.request();
    if (!ref.mounted) return;
    if (!perm.isGranted) {
      state = state.copyWith(
        status: perm.isPermanentlyDenied || perm.isRestricted
            ? AnalyzerStatus.deniedForever
            : AnalyzerStatus.denied,
      );
      return;
    }
    try {
      history.clear();
      _mic = mic;
      final analyzer = _analyzer = await createAnalyzer(
        sampleRate: mic.sampleRate,
        maxFormantHz: state.band.maxFormantHz,
      );
      _framesSub = analyzer.frames.listen(
        history.addAll,
        onError: (Object _) => _fail(),
      );
      final audio = await mic.start();
      _audioSub = audio.listen(analyzer.add, onError: (Object _) => _fail());
      if (!ref.mounted) {
        await _teardown();
        return;
      }
      state = state.copyWith(status: AnalyzerStatus.listening);
    } catch (_) {
      await _fail();
    }
  }

  Future<void> stop() async {
    state = state.copyWith(status: AnalyzerStatus.idle); // instant UI feedback
    await _teardown();
  }

  /// Changing the band changes the formant ceiling, so a running analysis
  /// restarts.
  Future<void> setBand(TargetBand band) async {
    if (band == state.band) return;
    final wasRunning = state.status == AnalyzerStatus.listening;
    if (wasRunning) await stop();
    state = state.copyWith(band: band);
    if (wasRunning) await start();
  }

  Future<void> openSettings() => ref.read(micPermissionProvider).openSettings();

  Future<void> _fail() async {
    await _teardown();
    if (ref.mounted) state = state.copyWith(status: AnalyzerStatus.error);
  }

  Future<void> _teardown() async {
    final audioSub = _audioSub, framesSub = _framesSub;
    final mic = _mic, analyzer = _analyzer;
    _audioSub = _framesSub = null;
    _mic = null;
    _analyzer = null;
    // Stop capturing first: it must never wait on stream cancellation
    // (which can wait for the stream to end).
    await mic?.stop();
    await audioSub?.cancel();
    await framesSub?.cancel();
    await analyzer?.dispose();
  }
}
