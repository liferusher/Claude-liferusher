import 'package:material_ui/material_ui.dart';

import '../../../core/dsp_ffi/analysis_engine.dart';

/// Rolling window of recent analysis frames. Painters listen to it directly
/// (repaint: history) so new frames never rebuild the widget tree.
class FrameHistory extends ChangeNotifier {
  FrameHistory({this.window = const Duration(seconds: 8)});

  final Duration window;
  final List<AnalysisFrame> _frames = [];

  List<AnalysisFrame> get frames => List.unmodifiable(_frames);
  double get latestTime => _frames.isEmpty ? 0 : _frames.last.t;
  bool get isEmpty => _frames.isEmpty;

  void addAll(List<AnalysisFrame> batch) {
    if (batch.isEmpty) return;
    _frames.addAll(batch);
    final cutoff = latestTime - window.inMilliseconds / 1000.0;
    final drop = _frames.indexWhere((f) => f.t >= cutoff);
    if (drop > 0) _frames.removeRange(0, drop);
    notifyListeners();
  }

  void clear() {
    _frames.clear();
    notifyListeners();
  }

  /// Most recent voiced frame no older than [maxAge] seconds.
  AnalysisFrame? latestVoiced({double maxAge = 0.3}) {
    for (var i = _frames.length - 1; i >= 0; i--) {
      final f = _frames[i];
      if (latestTime - f.t > maxAge) return null;
      if (f.voiced) return f;
    }
    return null;
  }

  /// Median of F1/F2 over voiced frames in the last [secs] seconds, for a
  /// steadier vowel-chart dot. Null when not enough data.
  ({double f1, double f2})? recentFormants({double secs = 0.25}) {
    final f1 = <double>[], f2 = <double>[];
    for (var i = _frames.length - 1; i >= 0; i--) {
      final f = _frames[i];
      if (latestTime - f.t > secs) break;
      if (f.voiced && !f.f1.isNaN && !f.f2.isNaN) {
        f1.add(f.f1);
        f2.add(f.f2);
      }
    }
    if (f1.length < 3) return null;
    f1.sort();
    f2.sort();
    return (f1: f1[f1.length ~/ 2], f2: f2[f2.length ~/ 2]);
  }
}
