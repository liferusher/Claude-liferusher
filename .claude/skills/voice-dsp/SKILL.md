---
name: voice-dsp
description: Use when writing, changing or debugging the voice analysis code in voice_app/native/dsp (pitch/F0, formants F1-F3, resonance score, intonation, speaking rate, CPPS/H1-H2, WORLD simulation) or its Dart FFI bindings. Covers algorithms, parameters, units and the mandatory Praat validation gate.
---

# Voice DSP (C++ core + Dart FFI)

The voice analysis runs in one C++ library at `voice_app/native/dsp/`, called from Flutter through `dart:ffi`. The same code runs on iOS, Android and Linux. Accuracy is a product promise, so **every change is measured against Praat before it is committed.**

## Fixed conventions
- **Input:** mono float32 in [-1, 1]. The internal rate is 44 100 Hz; resample anything else first.
- **Frames:** 40 ms window, 10 ms hop. Timestamps are frame centres, in seconds.
- **Units:**
  - frequencies in Hz (double)
  - pitch intervals in semitones: `12*log2(f/ref)`, with ref = 100 Hz unless stated otherwise
  - levels in dB
  - never mix units in one API
- **Unvoiced frames:** F0 = 0 and formants = NaN. Never use 0 as a formant value.
- **API:** pure C (`extern "C"`), with plain structs only and no C++ types crossing the boundary. Each function has a stateful `*_create / *_process / *_destroy` trio. No allocation inside `*_process` on the real-time path.
- **Threads:** no locks and no I/O inside DSP code. The caller (a Dart isolate) owns threading.

## Algorithms: keep these unless validation proves something better
| Metric | Method | Key parameters |
|---|---|---|
| F0 | pYIN (probabilistic YIN + HMM Viterbi) | 50–600 Hz range (per user), thresholds Beta(2,18), 20-cent pitch bins |
| Formants | Burg LPC, Praat-style | resample to 11 kHz, pre-emphasis from 50 Hz, Gaussian window, order 10 (lower voices) or 12, root solving, keep bandwidth < 400 Hz, 5-frame median |
| Resonance score | mean of log(F1, F2, F3) over voiced frames | z-score against the user's baseline; raw Fn also exposed |
| Intonation | F0 SD and range in semitones; phrase-final slope via linear fit over the last 300 ms before a pause ≥ 250 ms | slope in st/s, labelled rise/fall/flat at ±2 st/s |
| Speaking rate | de Jong & Wempe syllable nuclei (intensity peaks, voiced, dip ≥ 2 dB) | syllables/s over phonation time |
| Vocal weight (v2, experimental) | CPPS and H1–H2 corrected for formants (Iseli–Alwan) | report only relative to the user's baseline |
| Simulation (v2) | WORLD vocoder (BSD): F0 scale and spectral-envelope frequency warp, independently | offline on clips, not live |

When you deviate from a parameter, write the reason in a comment, citing the paper or Praat docs.

## Validation gate (required before committing a DSP change)
1. `cmake -S voice_app/native/dsp -B build/dsp && cmake --build build/dsp && ctest --test-dir build/dsp --output-on-failure`
2. `python -I voice_app/tools/validate/run.py`: compares against `praat-parselmouth` on synthetic vowels (known F0 and formants) and on the reference corpus.
3. **Pass criteria:**
   - F0: median absolute error ≤ 1%, and 0 octave errors on clean synthetic signals
   - F1 and F2: within 5%; F3: within 8%, on steady vowels
   - no regression of more than 0.5 percentage points against `voice_app/tools/validate/baseline.json`
4. Paste the summary table into the commit message. Only update `baseline.json` when the change is a deliberate improvement.

## Measured accuracy (validation run, 124 synthetic voices)
- F0: median error 0.19%, worst case 0.55%, 0 octave errors (Praat: 0.12% / 0.51% / 0).
- F2 0.8%, F3 0.3% median error at every pitch. (Praat's raw Formant object gives 10.8% / 39.5% here, because it keeps wide "tilt" poles; we drop poles with bandwidth > 700 Hz.)
- **F1 gets worse with pitch, as in Praat:** about 1% at 90–120 Hz, 2.6% at 160 Hz, 4–5% at 200–250 Hz, and 8% (worst 14%) at 300 Hz.
- **Consequence for the app:** at higher pitches, the resonance score and feedback must weight F2/F3 more than F1. Never show F1 to one-Hz precision; round it, and show it as a trend.

## Pitfalls
- Octave errors at high pitch (above 300 Hz) and in creaky voice: check the HMM transition width before touching the thresholds.
- Formants for high-F0 voices: harmonics are far apart, so LPC can lock onto a harmonic. Test synthetic vowels at F0 = 250–350 Hz every time.
- Phone microphones are uncalibrated and use AGC. Absolute dB and spectral-tilt numbers are not reliable, so only show trends relative to the baseline.
- Dart FFI: pass `Pointer<Float>` buffers allocated once with `calloc` and reused; free them in `dispose()`.
