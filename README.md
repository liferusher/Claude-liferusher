# Daybook

A personal dashboard: live clock, task list, scratch notes, quick links, and a
view of my GitHub repositories.

Source: `dashboard/index.html`

## Published page

The dashboard runs as a private Claude artifact:
https://claude.ai/code/artifact/d2e6ce35-c036-4cbc-a103-42f1626ee910

Tasks, notes and links persist through the artifact `db` capability, so they
follow the page across devices and sessions. Opened as a plain file outside
that runtime, the page falls back to `localStorage` and says so.

## Repository panel

The repository list is a snapshot captured on 6 September 2026 — names,
visibility and last-push timestamps. Relative ages ("9m ago", "55d ago")
recompute in the browser, so they stay correct; the underlying list only
changes when the page is republished.

## voice_app (in progress)

A privacy-first voice training app (Flutter, iOS + Android) for trans and non-binary voice training: pitch, resonance, intonation and articulation.

- `voice_app/native/dsp/`: C++ analysis core (pYIN pitch, Praat-style Burg formants), with a C API for Dart FFI.
- `voice_app/tools/validate/`: accuracy check against Praat on synthetic voices; see `report.md`.

```sh
cmake -S voice_app/native/dsp -B build/dsp && cmake --build build/dsp && ctest --test-dir build/dsp --output-on-failure
python3 -m venv voice_app/tools/validate/.venv && voice_app/tools/validate/.venv/bin/pip install -r voice_app/tools/validate/requirements.txt
voice_app/tools/validate/.venv/bin/python -I voice_app/tools/validate/run.py
```
