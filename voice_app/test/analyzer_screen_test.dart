import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:voice_app/core/audio/mic_source.dart';
import 'package:voice_app/core/dsp_ffi/analysis_engine.dart';
import 'package:voice_app/features/analyzer/presentation/analyzer_controller.dart';
import 'package:voice_app/main.dart';

class FakeMic implements MicSource {
  final controller = StreamController<Float32List>();
  bool started = false;
  @override
  int get sampleRate => 44100;
  @override
  Future<Stream<Float32List>> start() async {
    started = true;
    return controller.stream;
  }

  @override
  Future<void> stop() async {
    started = false;
    await controller
        .close(); // like the real recorder: stopping ends the stream
  }

  @override
  Future<void> dispose() async {}
}

class FakeAnalyzer implements VoiceAnalyzer {
  final controller = StreamController<List<AnalysisFrame>>.broadcast();
  @override
  Stream<List<AnalysisFrame>> get frames => controller.stream;
  @override
  void add(Float32List samples) {}
  @override
  Future<void> dispose() async => unawaited(controller.close());
}

class FakePermission implements MicPermission {
  FakePermission(this.status);
  final PermissionStatus status;
  @override
  Future<PermissionStatus> request() async => status;
  @override
  Future<void> openSettings() async {}
}

void main() {
  late FakeMic mic;
  late FakeAnalyzer analyzer;

  Widget app({PermissionStatus perm = PermissionStatus.granted}) {
    mic = FakeMic();
    analyzer = FakeAnalyzer();
    return ProviderScope(
      overrides: [
        micSourceProvider.overrideWithValue(mic),
        micPermissionProvider.overrideWithValue(FakePermission(perm)),
        voiceAnalyzerFactoryProvider.overrideWithValue(
          ({required sampleRate, required maxFormantHz}) async => analyzer,
        ),
      ],
      child: const VoiceApp(),
    );
  }

  testWidgets('shows live pitch, note and range from analysis frames', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    expect(find.text('Start listening'), findsOneWidget);

    await tester.tap(find.text('Start listening'));
    await tester.pumpAndSettle();
    expect(mic.started, isTrue);
    expect(find.text('Microphone on'), findsOneWidget);

    analyzer.controller.add([
      for (var i = 0; i < 30; i++)
        AnalysisFrame(
          t: i * 0.01,
          f0Hz: 200,
          voicedProb: 0.9,
          f1: 520,
          f2: 1840,
          f3: 2900,
        ),
    ]);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(find.text('200 Hz'), findsOneWidget);
    expect(find.text('G3 · In range'), findsOneWidget);
    expect(find.text('F1 ≈ 520 Hz · F2 ≈ 1840 Hz'), findsOneWidget);

    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    expect(mic.started, isFalse);
    expect(find.text('Start listening'), findsOneWidget);
  });

  testWidgets('explains when microphone permission is denied', (tester) async {
    await tester.pumpWidget(app(perm: PermissionStatus.permanentlyDenied));
    await tester.tap(find.text('Start listening'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 1000));
    await tester.pumpAndSettle();
    expect(find.text('Microphone access needed'), findsOneWidget);
    expect(find.text('Open settings'), findsOneWidget);
    expect(mic.started, isFalse);
  });

  testWidgets('Dutch translation is complete on this screen', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('nl')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('Begin met luisteren'), findsOneWidget);
    expect(find.text('Live stem'), findsOneWidget);
    expect(find.text('Doelbereik'), findsOneWidget);
  });
}
