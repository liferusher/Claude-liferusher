"""Validate voicedsp against ground truth and Praat (via parselmouth).

Usage (from the repo root):
    voice_app/tools/validate/.venv/bin/python -I voice_app/tools/validate/run.py
        [--no-build] [--update-baseline]

Builds the shared library with CMake, analyses every synthetic case with
both voicedsp (through ctypes, the same C API Dart uses) and Praat, writes
report.md next to this file and exits non-zero when a pass criterion fails.

Pass criteria (see .claude/skills/voice-dsp/SKILL.md):
  * F0: per-case median absolute error <= 1 %, zero octave errors on clean
    signals, >= 95 % of steady frames voiced
  * Formants: median over cases of the per-case median error
    F1 <= 5 %, F2 <= 5 %, F3 <= 8 %
  * No metric worse than baseline.json by > 0.5 percentage points
"""
from __future__ import annotations

import argparse
import ctypes
import json
import math
import subprocess
import sys
from pathlib import Path

import numpy as np
import parselmouth

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import synth  # noqa: E402

REPO = HERE.parents[2]
DSP_SRC = REPO / "voice_app" / "native" / "dsp"
BUILD = REPO / "build" / "dsp"
FMIN, FMAX = 50.0, 600.0
EDGE = 0.1  # ignore first/last 100 ms

F0_MAX_ERR = 1.0
FORMANT_MAX_ERR = (5.0, 5.0, 8.0)
REGRESSION_PP = 0.5


class VdFrame(ctypes.Structure):
    _fields_ = [("t", ctypes.c_double), ("f0_hz", ctypes.c_float),
                ("voiced_prob", ctypes.c_float),
                ("f", ctypes.c_float * 3), ("bw", ctypes.c_float * 3)]


def build() -> None:
    subprocess.run(["cmake", "-S", str(DSP_SRC), "-B", str(BUILD),
                    "-DCMAKE_BUILD_TYPE=Release"], check=True,
                   stdout=subprocess.DEVNULL)
    subprocess.run(["cmake", "--build", str(BUILD), "-j"], check=True,
                   stdout=subprocess.DEVNULL)


def load_lib() -> ctypes.CDLL:
    lib = ctypes.CDLL(str(BUILD / "libvoicedsp.so"))
    lib.vd_analyze_offline.argtypes = [
        ctypes.POINTER(ctypes.c_float), ctypes.c_int, ctypes.c_int,
        ctypes.c_float, ctypes.c_float, ctypes.c_float,
        ctypes.POINTER(VdFrame), ctypes.c_int]
    lib.vd_max_frames.argtypes = [ctypes.c_int, ctypes.c_int]
    return lib


def ours(lib, case: synth.Case):
    x = np.ascontiguousarray(case.signal, dtype=np.float32)
    cap = lib.vd_max_frames(len(x), synth.SR)
    out = (VdFrame * cap)()
    n = lib.vd_analyze_offline(
        x.ctypes.data_as(ctypes.POINTER(ctypes.c_float)), len(x), synth.SR,
        FMIN, FMAX, case.max_formant, out, cap)
    t = np.array([out[i].t for i in range(n)])
    f0 = np.array([out[i].f0_hz for i in range(n)], dtype=float)
    fm = np.array([[out[i].f[k] for k in range(3)] for i in range(n)], dtype=float)
    return t, f0, fm


def praat(case: synth.Case, t: np.ndarray):
    snd = parselmouth.Sound(case.signal.astype(np.float64), synth.SR)
    pitch = snd.to_pitch_ac(time_step=0.01, pitch_floor=FMIN,
                            pitch_ceiling=FMAX)
    formant = snd.to_formant_burg(time_step=0.01, max_number_of_formants=5,
                                  maximum_formant=case.max_formant,
                                  window_length=0.025, pre_emphasis_from=50)
    f0 = np.array([pitch.get_value_at_time(tt) for tt in t], dtype=float)
    f0 = np.nan_to_num(f0, nan=0.0)
    fm = np.array([[formant.get_value_at_time(k + 1, tt) for k in range(3)]
                   for tt in t], dtype=float)
    return f0, fm


def f0_stats(t, f0, truth_track):
    secs = len(truth_track) / synth.SR
    mask = (t > EDGE) & (t < secs - EDGE)
    idx = np.clip((t[mask] * synth.SR).astype(int), 0, len(truth_track) - 1)
    truth = truth_track[idx]
    est = f0[mask]
    voiced = est > 0
    ratio = est[voiced] / truth[voiced]
    err = np.abs(ratio - 1) * 100
    return {
        "voiced_pct": 100.0 * voiced.mean() if len(voiced) else 0.0,
        "median_err": float(np.median(err)) if len(err) else math.inf,
        "p95_err": float(np.percentile(err, 95)) if len(err) else math.inf,
        "octave_errors": int(np.sum((ratio > 1.4) | (ratio < 0.71))),
    }


def formant_stats(t, fm, truth, secs, voiced):
    mask = (t > EDGE) & (t < secs - EDGE) & voiced
    out = []
    for k in range(3):
        v = fm[mask, k]
        v = v[~np.isnan(v)]
        out.append(float(np.median(np.abs(v / truth[k] - 1)) * 100)
                   if len(v) else math.inf)
    return out


def fmt(v, digits=2):
    return "inf" if not math.isfinite(v) else f"{v:.{digits}f}"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--no-build", action="store_true")
    ap.add_argument("--update-baseline", action="store_true")
    args = ap.parse_args()
    if not args.no_build:
        build()
    lib = load_lib()

    rows, failures = [], []
    for case in synth.build_cases():
        t, f0, fm = ours(lib, case)
        pf0, pfm = praat(case, t)
        secs = len(case.signal) / synth.SR
        r = {"name": case.name, "realistic": case.realistic,
             "ours": f0_stats(t, f0, case.f0_truth),
             "praat": f0_stats(t, pf0, case.f0_truth)}
        if case.formants:
            r["ours_fm"] = formant_stats(t, fm, case.formants, secs, f0 > 0)
            r["praat_fm"] = formant_stats(t, pfm, case.formants, secs, pf0 > 0)
        rows.append(r)
        o = r["ours"]
        if o["median_err"] > F0_MAX_ERR:
            failures.append(f"{case.name}: F0 median error {o['median_err']:.2f}%")
        if not case.realistic and o["octave_errors"] > 0:
            failures.append(f"{case.name}: {o['octave_errors']} octave errors")
        if o["voiced_pct"] < 95:
            failures.append(f"{case.name}: only {o['voiced_pct']:.0f}% voiced")

    # aggregate formant criteria
    def agg(key, k, subset=None):
        vals = [r[key][k] for r in rows if key in r and (subset is None or subset(r))]
        return float(np.median(vals))

    summary = {
        "f0_median_err": float(np.median([r["ours"]["median_err"] for r in rows])),
        "f0_worst_err": float(max(r["ours"]["median_err"] for r in rows)),
        "f0_octave_errors": int(sum(r["ours"]["octave_errors"] for r in rows)),
        "praat_f0_median_err": float(np.median([r["praat"]["median_err"] for r in rows])),
        "praat_f0_worst_err": float(max(r["praat"]["median_err"] for r in rows)),
        "praat_f0_octave_errors": int(sum(r["praat"]["octave_errors"] for r in rows)),
    }
    for k in range(3):
        summary[f"F{k+1}_median_err"] = agg("ours_fm", k)
        summary[f"praat_F{k+1}_median_err"] = agg("praat_fm", k)
        if summary[f"F{k+1}_median_err"] > FORMANT_MAX_ERR[k]:
            failures.append(f"F{k+1} median error {summary[f'F{k+1}_median_err']:.2f}% "
                            f"> {FORMANT_MAX_ERR[k]}%")

    baseline_path = HERE / "baseline.json"
    if baseline_path.exists() and not args.update_baseline:
        base = json.loads(baseline_path.read_text())
        for key in ("f0_median_err", "F1_median_err", "F2_median_err", "F3_median_err"):
            if summary[key] > base[key] + REGRESSION_PP:
                failures.append(f"regression: {key} {summary[key]:.2f}% vs baseline "
                                f"{base[key]:.2f}%")

    write_report(rows, summary, failures)
    print_summary(summary, failures)
    if not failures and (args.update_baseline or not baseline_path.exists()):
        baseline_path.write_text(json.dumps(summary, indent=2) + "\n")
        print(f"baseline written to {baseline_path.relative_to(REPO)}")
    return 1 if failures else 0


def print_summary(s, failures):
    print("\n                 voicedsp    Praat")
    print(f"F0 median err   {s['f0_median_err']:7.3f}%  {s['praat_f0_median_err']:7.3f}%")
    print(f"F0 worst case   {s['f0_worst_err']:7.3f}%  {s['praat_f0_worst_err']:7.3f}%")
    print(f"F0 octave errs  {s['f0_octave_errors']:7d}   {s['praat_f0_octave_errors']:7d}")
    for k in range(3):
        print(f"F{k+1} median err   {s[f'F{k+1}_median_err']:7.2f}%  "
              f"{s[f'praat_F{k+1}_median_err']:7.2f}%")
    print("\nPASS" if not failures else "\nFAIL:\n  " + "\n  ".join(failures))


def write_report(rows, s, failures):
    L = ["# voicedsp validation report", "",
         "Synthetic voices with known pitch and formants (see `synth.py`), "
         "analysed by voicedsp and by Praat "
         f"{parselmouth.PRAAT_VERSION} (`To Pitch (ac)`, `To Formant (burg)`). "
         "Errors are median absolute relative errors over steady frames.", "",
         "## Summary", "",
         "| Metric | voicedsp | Praat | Target |", "|---|---|---|---|",
         f"| F0 median error | {s['f0_median_err']:.3f}% | {s['praat_f0_median_err']:.3f}% | ≤ 1% per case |",
         f"| F0 worst case | {s['f0_worst_err']:.3f}% | {s['praat_f0_worst_err']:.3f}% | ≤ 1% |",
         f"| F0 octave errors | {s['f0_octave_errors']} | {s['praat_f0_octave_errors']} | 0 on clean |"]
    for k, tgt in enumerate(FORMANT_MAX_ERR):
        L.append(f"| F{k+1} median error | {s[f'F{k+1}_median_err']:.2f}% | "
                 f"{s[f'praat_F{k+1}_median_err']:.2f}% | ≤ {tgt:g}% |")
    L += ["", "**Result: PASS**" if not failures else
          "**Result: FAIL**\n\n" + "\n".join(f"- {f}" for f in failures), "",
          "## Per case", "",
          "| Case | F0 err ours | F0 err Praat | voiced ours | oct ours/Praat "
          "| F1 ours/Praat | F2 ours/Praat | F3 ours/Praat |",
          "|---|---|---|---|---|---|---|---|"]
    for r in rows:
        o, p = r["ours"], r["praat"]
        fmc = ["–"] * 3
        if "ours_fm" in r:
            fmc = [f"{fmt(r['ours_fm'][k],1)} / {fmt(r['praat_fm'][k],1)}"
                   for k in range(3)]
        L.append(f"| {r['name']} | {fmt(o['median_err'],3)} | {fmt(p['median_err'],3)} "
                 f"| {o['voiced_pct']:.0f}% | {o['octave_errors']}/{p['octave_errors']} "
                 f"| {fmc[0]} | {fmc[1]} | {fmc[2]} |")
    (HERE / "report.md").write_text("\n".join(L) + "\n")


if __name__ == "__main__":
    sys.exit(main())
