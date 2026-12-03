---
name: flutter-conventions
description: Use when writing or changing Flutter/Dart code in voice_app (screens, state, database, audio capture, charts, localization, settings). Covers folder layout, Riverpod and Drift patterns, the en/nl l10n workflow, the calm/soft theme and the privacy rules.
---

# Flutter conventions for voice_app

## Layout
```
voice_app/lib/
  core/{audio,dsp_ffi,db,theme,l10n,util}
  features/{onboarding,analyzer,exercises,program,progress,settings,safety}/
    data/          repositories, Drift DAOs
    domain/        plain Dart models, no Flutter imports
    presentation/  widgets, screens, Riverpod providers
```
- One public widget per file, with `snake_case.dart` file names.
- Features never import another feature's `data/` folder. Shared code goes in `core/`.

## State and data
- **Riverpod** (with code generation). Use `Notifier`/`AsyncNotifier`, never `StateNotifier`. Providers live next to the screen that owns them.
- **Drift** (SQLite) is the only store for structured data. Settings go in a `settings` table, not SharedPreferences.
  - Schema changes need a migration plus a migration test.
- **Recordings** are WAV files under `getApplicationDocumentsDirectory()/recordings/`, referenced from the DB by path. Delete them according to the user's retention setting.

## Audio pipeline
- `record` streams PCM16 into a `core/audio` ring buffer, then into a long-lived **isolate** that calls the DSP through FFI.
- The isolate sends small result structs (not raw audio) to the UI, throttled to the display rate.
- The UI never does DSP work on the main isolate. Target end-to-end latency is under 100 ms.
- Live graphs use `CustomPainter` with a `RepaintBoundary`, and never rebuild the widget tree per frame.

## Localization
- Every user-visible string goes in `lib/core/l10n/app_en.arb` **and** `app_nl.arb`, generated with `flutter gen-l10n`. No hard-coded strings.
- Exercise content is not in ARB files (see the voice-content skill).

## Theme: calm and soft
- Pastel palette based on soft blue `#9FD3F2`, soft pink `#F5B6C8`, warm white `#FBF8F6`, and slate text `#3A4250`.
- Large radii (16–24), generous spacing, gentle animations (200–300 ms ease-out).
- Support light and dark mode. Contrast is at least WCAG AA, and Dynamic Type / text scaling is supported.
- Trans-flag colours appear only as subtle accents. The neutral icon option must stay neutral.

## Privacy rules (hard)
- No network calls, analytics, crash reporters or ad SDKs. Don't add the `INTERNET` permission in release builds.
- Before adding any package, check that it makes no network calls and has no telemetry.
- Microphone use is only on screens where the user started recording, with a visible recording indicator.
- "Delete all data" must remove the DB **and** the recordings folder.

## Flutter 3.50+ specifics (learned the hard way)
- Material lives in the `material_ui` package: `import 'package:material_ui/material_ui.dart';` (not `package:flutter/material.dart`).
- **Localization delegates:** don't use the generated `AppLocalizations.localizationsDelegates`. It still points at the old `flutter_localizations` Material delegate, which material_ui widgets don't recognise, and that crashes with "No MaterialLocalizations found". List the delegates explicitly: `AppLocalizations.delegate`, material_ui `GlobalMaterialLocalizations.delegate`, cupertino_ui `GlobalCupertinoLocalizations.delegate`, flutter_localizations `GlobalWidgetsLocalizations.delegate`. See `lib/main.dart`.
- **Riverpod 3:** never use `ref` in teardown that may run during disposal. Keep session resources in fields, and check `ref.mounted` after every `await`.
- **Stopping audio:** stop the recorder **before** cancelling its stream subscription, and never `await` a broadcast `StreamController.close()`. Either can wait forever, which leaves the microphone on.
- Host tests that need the native library load `build/dsp/libvoicedsp.so` (build it with CMake first).

## Quality gate before committing
`dart format .`, `flutter analyze` with zero issues, and `flutter test` all green. New logic gets unit tests; new screens get a widget test.
