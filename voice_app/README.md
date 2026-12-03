# voice_app

Privacy-first voice training app (Flutter; Android now, iOS via Codemagic later).

| Path | What |
|---|---|
| `lib/core/audio/` | Microphone capture (PCM16 → float, phone processing off) |
| `lib/core/dsp_ffi/` | Background isolate running the native analysis |
| `lib/features/analyzer/` | Live pitch trace, target band, vowel chart |
| `lib/core/l10n/` | English + Dutch strings (`app_en.arb`, `app_nl.arb`) |
| `packages/voicedsp_ffi/` | Dart FFI plugin; builds `native/dsp` for Android/iOS |
| `native/dsp/` | C++ pitch/formant library (validated against Praat) |
| `tools/validate/` | Praat comparison harness |

## Develop

```sh
# from the repo root: build the native lib for host tests
cmake -S voice_app/native/dsp -B build/dsp && cmake --build build/dsp
cd voice_app
flutter analyze && flutter test
(cd packages/voicedsp_ffi && flutter test)
flutter build apk --release --split-per-abi
```
