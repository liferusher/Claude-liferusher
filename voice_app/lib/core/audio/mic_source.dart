import 'dart:async';
import 'dart:typed_data';

import 'package:record/record.dart';

/// A source of mono float32 audio. Abstract so tests can fake it.
abstract class MicSource {
  int get sampleRate;

  /// Starts capturing; the stream ends when [stop] is called.
  Future<Stream<Float32List>> start();

  Future<void> stop();

  Future<void> dispose();
}

/// Microphone capture via the `record` package: PCM16, mono, 44.1 kHz, with
/// all phone-side processing (auto gain, echo cancellation, noise
/// suppression) switched off so the analysis sees the real voice.
class RecordMicSource implements MicSource {
  RecordMicSource({this.sampleRate = 44100});

  @override
  final int sampleRate;
  final AudioRecorder _recorder = AudioRecorder();
  int? _carry; // odd byte left over between chunks

  @override
  Future<Stream<Float32List>> start() async {
    _carry = null;
    final bytes = await _recorder.startStream(
      RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: sampleRate,
        numChannels: 1,
        autoGain: false,
        echoCancel: false,
        noiseSuppress: false,
        androidConfig: const AndroidRecordConfig(
          // VOICE_RECOGNITION: tuned for analysis, no AGC on compliant devices
          audioSource: AndroidAudioSource.voiceRecognition,
          manageBluetooth: false,
        ),
      ),
    );
    return bytes.map(_toFloat);
  }

  Float32List _toFloat(Uint8List chunk) {
    var data = chunk;
    if (_carry != null) {
      data = Uint8List(chunk.length + 1)
        ..[0] = _carry!
        ..setRange(1, chunk.length + 1, chunk);
      _carry = null;
    }
    final n = data.length ~/ 2;
    if (data.length.isOdd) _carry = data[data.length - 1];
    final view = ByteData.sublistView(data);
    final out = Float32List(n);
    for (var i = 0; i < n; i++) {
      out[i] = view.getInt16(2 * i, Endian.little) / 32768.0;
    }
    return out;
  }

  @override
  Future<void> stop() async {
    if (await _recorder.isRecording()) await _recorder.stop();
  }

  @override
  Future<void> dispose() => _recorder.dispose();
}
