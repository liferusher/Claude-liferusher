import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_nl.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('nl'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Voice practice'**
  String get appTitle;

  /// No description provided for @analyzerTitle.
  ///
  /// In en, this message translates to:
  /// **'Live voice'**
  String get analyzerTitle;

  /// No description provided for @testBuild.
  ///
  /// In en, this message translates to:
  /// **'Test build'**
  String get testBuild;

  /// No description provided for @startListening.
  ///
  /// In en, this message translates to:
  /// **'Start listening'**
  String get startListening;

  /// No description provided for @stopListening.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stopListening;

  /// No description provided for @micOn.
  ///
  /// In en, this message translates to:
  /// **'Microphone on'**
  String get micOn;

  /// No description provided for @speakToStart.
  ///
  /// In en, this message translates to:
  /// **'Speak or hum to see your pitch'**
  String get speakToStart;

  /// No description provided for @pitchLabel.
  ///
  /// In en, this message translates to:
  /// **'Pitch'**
  String get pitchLabel;

  /// No description provided for @resonanceLabel.
  ///
  /// In en, this message translates to:
  /// **'Resonance (vowel chart)'**
  String get resonanceLabel;

  /// No description provided for @resonanceHint.
  ///
  /// In en, this message translates to:
  /// **'Brighter, smaller-sounding resonance moves the dot left; darker, bigger resonance moves it right.'**
  String get resonanceHint;

  /// No description provided for @formantReadout.
  ///
  /// In en, this message translates to:
  /// **'F1 ≈ {f1} Hz · F2 ≈ {f2} Hz'**
  String formantReadout(int f1, int f2);

  /// No description provided for @targetLabel.
  ///
  /// In en, this message translates to:
  /// **'Target range'**
  String get targetLabel;

  /// No description provided for @targetHint.
  ///
  /// In en, this message translates to:
  /// **'Temporary presets. You\'ll set your own range later.'**
  String get targetHint;

  /// No description provided for @bandHigher.
  ///
  /// In en, this message translates to:
  /// **'Higher (165–255 Hz)'**
  String get bandHigher;

  /// No description provided for @bandMiddle.
  ///
  /// In en, this message translates to:
  /// **'Middle (145–175 Hz)'**
  String get bandMiddle;

  /// No description provided for @bandLower.
  ///
  /// In en, this message translates to:
  /// **'Lower (85–155 Hz)'**
  String get bandLower;

  /// No description provided for @bandOff.
  ///
  /// In en, this message translates to:
  /// **'No target'**
  String get bandOff;

  /// No description provided for @inRange.
  ///
  /// In en, this message translates to:
  /// **'In range'**
  String get inRange;

  /// No description provided for @belowRange.
  ///
  /// In en, this message translates to:
  /// **'Below range'**
  String get belowRange;

  /// No description provided for @aboveRange.
  ///
  /// In en, this message translates to:
  /// **'Above range'**
  String get aboveRange;

  /// No description provided for @micNeededTitle.
  ///
  /// In en, this message translates to:
  /// **'Microphone access needed'**
  String get micNeededTitle;

  /// No description provided for @micNeededBody.
  ///
  /// In en, this message translates to:
  /// **'The app only listens while this screen shows “Microphone on”. Nothing is saved or sent anywhere.'**
  String get micNeededBody;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get tryAgain;

  /// No description provided for @openSettings.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get openSettings;

  /// No description provided for @micError.
  ///
  /// In en, this message translates to:
  /// **'The microphone could not be started. Please try again.'**
  String get micError;

  /// No description provided for @privacyNote.
  ///
  /// In en, this message translates to:
  /// **'Your voice is analysed on this phone only.'**
  String get privacyNote;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'nl'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'nl':
      return AppLocalizationsNl();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
