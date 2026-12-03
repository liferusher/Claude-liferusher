// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Voice practice';

  @override
  String get analyzerTitle => 'Live voice';

  @override
  String get testBuild => 'Test build';

  @override
  String get startListening => 'Start listening';

  @override
  String get stopListening => 'Stop';

  @override
  String get micOn => 'Microphone on';

  @override
  String get speakToStart => 'Speak or hum to see your pitch';

  @override
  String get pitchLabel => 'Pitch';

  @override
  String get resonanceLabel => 'Resonance (vowel chart)';

  @override
  String get resonanceHint =>
      'Brighter, smaller-sounding resonance moves the dot left; darker, bigger resonance moves it right.';

  @override
  String formantReadout(int f1, int f2) {
    return 'F1 ≈ $f1 Hz · F2 ≈ $f2 Hz';
  }

  @override
  String get targetLabel => 'Target range';

  @override
  String get targetHint =>
      'Temporary presets. You\'ll set your own range later.';

  @override
  String get bandHigher => 'Higher (165–255 Hz)';

  @override
  String get bandMiddle => 'Middle (145–175 Hz)';

  @override
  String get bandLower => 'Lower (85–155 Hz)';

  @override
  String get bandOff => 'No target';

  @override
  String get inRange => 'In range';

  @override
  String get belowRange => 'Below range';

  @override
  String get aboveRange => 'Above range';

  @override
  String get micNeededTitle => 'Microphone access needed';

  @override
  String get micNeededBody =>
      'The app only listens while this screen shows “Microphone on”. Nothing is saved or sent anywhere.';

  @override
  String get tryAgain => 'Try again';

  @override
  String get openSettings => 'Open settings';

  @override
  String get micError =>
      'The microphone could not be started. Please try again.';

  @override
  String get privacyNote => 'Your voice is analysed on this phone only.';
}
