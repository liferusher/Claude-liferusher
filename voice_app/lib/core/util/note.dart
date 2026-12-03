import 'dart:math' as math;

const _names = [
  'C',
  'C#',
  'D',
  'D#',
  'E',
  'F',
  'F#',
  'G',
  'G#',
  'A',
  'A#',
  'B',
];

/// Note name for a frequency, e.g. 440 Hz -> "A4". Mirrors vd_hz_to_note in
/// the native library so the UI isolate needs no FFI calls.
String? noteName(double hz) {
  if (hz <= 0 || hz.isNaN) return null;
  final midi = (69 + 12 * math.log(hz / 440) / math.ln2).round();
  final octave = (midi / 12).floor() - 1;
  return '${_names[midi % 12]}$octave';
}
