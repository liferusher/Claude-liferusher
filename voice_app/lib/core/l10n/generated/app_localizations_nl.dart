// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Dutch Flemish (`nl`).
class AppLocalizationsNl extends AppLocalizations {
  AppLocalizationsNl([String locale = 'nl']) : super(locale);

  @override
  String get appTitle => 'Stemoefening';

  @override
  String get analyzerTitle => 'Live stem';

  @override
  String get testBuild => 'Testversie';

  @override
  String get startListening => 'Begin met luisteren';

  @override
  String get stopListening => 'Stop';

  @override
  String get micOn => 'Microfoon aan';

  @override
  String get speakToStart => 'Praat of neurie om je toonhoogte te zien';

  @override
  String get pitchLabel => 'Toonhoogte';

  @override
  String get resonanceLabel => 'Resonantie (klinkerkaart)';

  @override
  String get resonanceHint =>
      'Een helderdere, kleiner klinkende resonantie schuift de stip naar links; een donkerdere, grotere naar rechts.';

  @override
  String formantReadout(int f1, int f2) {
    return 'F1 ≈ $f1 Hz · F2 ≈ $f2 Hz';
  }

  @override
  String get targetLabel => 'Doelbereik';

  @override
  String get targetHint =>
      'Tijdelijke voorinstellingen. Later stel je je eigen bereik in.';

  @override
  String get bandHigher => 'Hoger (165–255 Hz)';

  @override
  String get bandMiddle => 'Midden (145–175 Hz)';

  @override
  String get bandLower => 'Lager (85–155 Hz)';

  @override
  String get bandOff => 'Geen doel';

  @override
  String get inRange => 'Binnen bereik';

  @override
  String get belowRange => 'Onder het bereik';

  @override
  String get aboveRange => 'Boven het bereik';

  @override
  String get micNeededTitle => 'Toegang tot de microfoon nodig';

  @override
  String get micNeededBody =>
      'De app luistert alleen zolang dit scherm “Microfoon aan” laat zien. Er wordt niets opgeslagen of verstuurd.';

  @override
  String get tryAgain => 'Opnieuw proberen';

  @override
  String get openSettings => 'Instellingen openen';

  @override
  String get micError =>
      'De microfoon kon niet worden gestart. Probeer het opnieuw.';

  @override
  String get privacyNote =>
      'Je stem wordt alleen op deze telefoon geanalyseerd.';
}
