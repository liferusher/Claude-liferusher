"""Synthetic test voices with known ground truth.

Klatt-style source-filter model:
  source  : band-limited harmonic series with 1/k amplitudes
            (-12 dB/oct glottal slope + 6 dB/oct lip radiation), optional
            jitter (cycle-to-cycle F0 perturbation) and aspiration noise
  filter  : cascade of 5 two-pole formant resonators (Klatt 1980)

Formant values: Hillenbrand et al. (1995) averages for adult men and women.
"""
from __future__ import annotations

import math
from dataclasses import dataclass

import numpy as np
from scipy.signal import lfilter

SR = 44100

# F1, F2, F3 (Hillenbrand 1995) + fixed F4, F5
VOWELS = {
    "male": {
        "a": (768, 1333, 2522, 3500, 4500),
        "e": (476, 2089, 2691, 3500, 4500),
        "i": (342, 2322, 3000, 3700, 4500),
        "o": (497, 910, 2459, 3500, 4500),
        "u": (378, 997, 2343, 3500, 4500),
    },
    "female": {
        "a": (936, 1551, 2815, 4300, 4950),
        "e": (536, 2530, 3047, 4300, 4950),
        "i": (437, 2761, 3372, 4300, 4950),
        "o": (555, 1035, 2828, 4300, 4950),
        "u": (459, 1105, 2735, 4300, 4950),
    },
}
BANDWIDTHS = (80, 100, 150, 250, 300)
# Praat convention: formant ceiling 5000 Hz for larger tracts, 5500 smaller.
MAX_FORMANT = {"male": 5000.0, "female": 5500.0}


@dataclass
class Case:
    name: str
    signal: np.ndarray        # float32, peak 0.5
    f0_truth: np.ndarray      # per-sample F0 in Hz
    formants: tuple | None    # (F1, F2, F3) or None
    tract: str
    max_formant: float
    realistic: bool           # jitter + noise added


def _source(f0_track: np.ndarray, jitter: float, rng) -> np.ndarray:
    f0 = f0_track.copy()
    if jitter > 0:
        # piecewise-constant per-cycle perturbation
        phase_cycles = np.cumsum(f0) / SR
        cycle = np.floor(phase_cycles).astype(int)
        pert = 1.0 + jitter * rng.standard_normal(cycle.max() + 2)
        f0 = f0 * pert[cycle]
    phase = 2 * np.pi * np.cumsum(f0) / SR
    x = np.zeros_like(phase)
    kmax = int(0.45 * SR / f0.min())
    for k in range(1, kmax + 1):
        amp = np.where(k * f0 < 0.45 * SR, 1.0 / k, 0.0)
        x += amp * np.sin(k * phase)
    return x


def _resonate(x: np.ndarray, f: float, bw: float) -> np.ndarray:
    t = 1.0 / SR
    c = -math.exp(-2 * math.pi * bw * t)
    b = 2 * math.exp(-math.pi * bw * t) * math.cos(2 * math.pi * f * t)
    a = 1 - b - c
    return lfilter([a], [1, -b, -c], x)


def vowel(f0_track: np.ndarray, formants, realistic: bool, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    x = _source(f0_track, 0.01 if realistic else 0.0, rng)
    if realistic:
        x = x + 0.02 * np.std(x) * rng.standard_normal(len(x))  # aspiration
    for f, bw in zip(formants, BANDWIDTHS):
        x = _resonate(x, f, bw)
    # 20 ms fade in/out
    n = int(0.02 * SR)
    ramp = np.linspace(0, 1, n)
    x[:n] *= ramp
    x[-n:] *= ramp[::-1]
    return (0.5 * x / np.max(np.abs(x))).astype(np.float32)


def build_cases(secs: float = 1.0) -> list[Case]:
    cases = []
    n = int(secs * SR)
    seed = 0
    f0s = (90, 120, 160, 200, 250, 300)
    for tract in ("male", "female"):
        for f0 in f0s:
            for v, fm in VOWELS[tract].items():
                for realistic in (False, True):
                    seed += 1
                    track = np.full(n, float(f0))
                    cases.append(Case(
                        name=f"{tract}-{v}-{f0}{'-real' if realistic else ''}",
                        signal=vowel(track, fm, realistic, seed),
                        f0_truth=track, formants=fm[:3], tract=tract,
                        max_formant=MAX_FORMANT[tract], realistic=realistic))
    # pitch glides (like siren exercises), exponential in time
    for tract, (lo, hi) in (("male", (100, 250)), ("female", (150, 350))):
        for realistic in (False, True):
            seed += 1
            t = np.arange(int(2 * SR)) / SR
            track = lo * (hi / lo) ** (t / t[-1])
            cases.append(Case(
                name=f"glide-{tract}-{lo}-{hi}{'-real' if realistic else ''}",
                signal=vowel(track, VOWELS[tract]["a"], realistic, seed),
                f0_truth=track, formants=None, tract=tract,
                max_formant=MAX_FORMANT[tract], realistic=realistic))
    return cases
