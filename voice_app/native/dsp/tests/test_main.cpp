// Unit tests for voicedsp. A tiny self-contained runner (no external test
// framework needed). Run via ctest or directly.
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <functional>
#include <random>
#include <string>
#include <vector>

#include "voicedsp.h"

namespace {

constexpr int kSr = 44100;
constexpr double kPi = 3.14159265358979323846;
int g_failed = 0, g_checks = 0;

#define CHECK(cond, ...)                                  \
  do {                                                    \
    ++g_checks;                                           \
    if (!(cond)) {                                        \
      ++g_failed;                                         \
      std::printf("  FAIL %s:%d: ", __FILE__, __LINE__);  \
      std::printf(__VA_ARGS__);                           \
      std::printf("\n");                                  \
    }                                                     \
  } while (0)

double median(std::vector<double> v) {
  if (v.empty()) return NAN;
  std::sort(v.begin(), v.end());
  return v[v.size() / 2];
}

std::vector<float> sine(double f0, double secs, double amp = 0.5) {
  std::vector<float> x(size_t(secs * kSr));
  for (size_t i = 0; i < x.size(); ++i)
    x[i] = float(amp * std::sin(2 * kPi * f0 * i / kSr));
  return x;
}

// Band-limited harmonic source with -12 dB/oct glottal tilt and +6 dB/oct
// radiation (net 1/k amplitudes), like the validation synthesiser.
std::vector<float> harmonic_source(double f0, double secs) {
  std::vector<float> x(size_t(secs * kSr));
  const int K = int(0.45 * kSr / f0);
  for (size_t i = 0; i < x.size(); ++i) {
    double s = 0.0;
    for (int k = 1; k <= K; ++k) s += std::sin(2 * kPi * k * f0 * i / kSr) / k;
    x[i] = float(s);
  }
  return x;
}

// Klatt 2-pole resonator with unity gain at DC.
void resonate(std::vector<float>& x, double f, double bw) {
  const double T = 1.0 / kSr;
  const double c = -std::exp(-2 * kPi * bw * T);
  const double b = 2 * std::exp(-kPi * bw * T) * std::cos(2 * kPi * f * T);
  const double a = 1 - b - c;
  double y1 = 0, y2 = 0;
  for (auto& v : x) {
    const double y = a * v + b * y1 + c * y2;
    y2 = y1;
    y1 = y;
    v = float(y);
  }
}

void normalise(std::vector<float>& x, double peak = 0.5) {
  double m = 0;
  for (float v : x) m = std::max(m, double(std::fabs(v)));
  if (m > 0)
    for (auto& v : x) v = float(v * peak / m);
}

std::vector<vd_frame> analyse(const std::vector<float>& x, float maxf = 5500) {
  std::vector<vd_frame> out(size_t(vd_max_frames(int(x.size()), kSr)));
  const int n = vd_analyze_offline(x.data(), int(x.size()), kSr, 50, 600, maxf,
                                   out.data(), int(out.size()));
  out.resize(size_t(n));
  return out;
}

// Frames away from the edges (skip first/last 100 ms).
template <typename F>
void steady(const std::vector<vd_frame>& fr, double secs, F fn) {
  for (const auto& f : fr)
    if (f.t > 0.1 && f.t < secs - 0.1) fn(f);
}

void test_notes() {
  std::printf("notes\n");
  char name[8];
  float cents;
  int midi = vd_hz_to_note(440.0, name, &cents);
  CHECK(midi == 69 && std::string(name) == "A4" && std::fabs(cents) < 1e-3,
        "440 Hz -> %s %d %.3f", name, midi, cents);
  midi = vd_hz_to_note(261.6256, name, &cents);
  CHECK(std::string(name) == "C4" && std::fabs(cents) < 0.01, "C4 got %s", name);
  midi = vd_hz_to_note(138.59, name, &cents);
  CHECK(std::string(name) == "C#3", "C#3 got %s", name);
  CHECK(vd_hz_to_note(0, name, &cents) == -1, "0 Hz should be -1");
  CHECK(std::fabs(vd_hz_to_semitones(200, 100) - 12.0) < 1e-9, "octave = 12 st");
}

void check_pitch(const char* label, const std::vector<float>& x, double f0) {
  const double secs = double(x.size()) / kSr;
  const auto fr = analyse(x);
  std::vector<double> err;
  int voiced = 0, total = 0, octave = 0;
  steady(fr, secs, [&](const vd_frame& f) {
    ++total;
    if (f.f0_hz > 0) {
      ++voiced;
      const double r = f.f0_hz / f0;
      if (r > 1.4 || r < 0.71) ++octave;
      err.push_back(std::fabs(r - 1.0));
    }
  });
  const double med = median(err) * 100.0;
  std::printf("  %-14s f0=%5.0f  voiced %3d/%3d  median err %.3f%%  octave %d\n",
              label, f0, voiced, total, med, octave);
  CHECK(voiced >= total * 0.95, "%s %.0f Hz: only %d/%d voiced", label, f0,
        voiced, total);
  CHECK(med <= 1.0, "%s %.0f Hz: median error %.3f%%", label, f0, med);
  CHECK(octave == 0, "%s %.0f Hz: %d octave errors", label, f0, octave);
}

void test_pitch_sines_and_pulses() {
  std::printf("pitch: sines and harmonic tones\n");
  for (double f0 : {80.0, 120.0, 200.0, 300.0, 450.0}) {
    check_pitch("sine", sine(f0, 1.0), f0);
    auto h = harmonic_source(f0, 1.0);
    normalise(h);
    check_pitch("harmonic", h, f0);
  }
}

void test_unvoiced() {
  std::printf("pitch: silence and noise are unvoiced\n");
  std::vector<float> silence(kSr, 0.0f);
  auto fr = analyse(silence);
  int voiced = 0;
  for (auto& f : fr) voiced += f.f0_hz > 0;
  CHECK(voiced == 0, "silence: %d voiced frames", voiced);

  std::mt19937 rng(42);
  std::normal_distribution<float> nd(0.0f, 0.1f);
  std::vector<float> noise(kSr);
  for (auto& v : noise) v = nd(rng);
  fr = analyse(noise);
  voiced = 0;
  for (auto& f : fr) voiced += f.f0_hz > 0;
  std::printf("  noise: %d/%zu voiced\n", voiced, fr.size());
  CHECK(voiced <= int(fr.size() / 20), "noise: %d voiced frames", voiced);
}

struct Vowel {
  const char* name;
  double f[5];
};

void test_formants() {
  std::printf("formants: synthetic vowels\n");
  // Hillenbrand et al. (1995) averages; F4/F5 fixed.
  const Vowel male[] = {{"a", {768, 1333, 2522, 3500, 4500}},
                        {"i", {342, 2322, 3000, 3700, 4500}},
                        {"u", {378, 997, 2343, 3500, 4500}}};
  const Vowel female[] = {{"a", {936, 1551, 2815, 4300, 4950}},
                          {"i", {437, 2761, 3372, 4300, 4950}},
                          {"u", {459, 1105, 2735, 4300, 4950}}};
  const double bws[5] = {80, 100, 150, 250, 300};
  struct Set { const Vowel* v; double f0; float maxf; const char* who; };
  const Set sets[] = {{male, 120, 5000, "male-tract"},
                      {female, 220, 5500, "female-tract"}};
  for (const auto& s : sets) {
    for (int vi = 0; vi < 3; ++vi) {
      const Vowel& v = s.v[vi];
      auto x = harmonic_source(s.f0, 1.0);
      for (int k = 0; k < 5; ++k) resonate(x, v.f[k], bws[k]);
      normalise(x);
      const auto fr = analyse(x, s.maxf);
      double err[3];
      for (int k = 0; k < 3; ++k) {
        std::vector<double> e;
        steady(fr, 1.0, [&](const vd_frame& f) {
          if (!std::isnan(f.f[k])) e.push_back(std::fabs(f.f[k] / v.f[k] - 1));
        });
        err[k] = median(e) * 100.0;
      }
      std::printf("  %-12s /%s/ f0=%3.0f  F1 %.1f%%  F2 %.1f%%  F3 %.1f%%\n",
                  s.who, v.name, s.f0, err[0], err[1], err[2]);
      // LPC pulls F1 towards the nearest harmonic when harmonics are far
      // apart (high F0). Praat shows the same bias (validation report):
      // ~1-3% up to 160 Hz, ~4-8% at 200-250 Hz. Limits follow that.
      const double f1_limit = s.f0 <= 160 ? 5.0 : 8.0;
      CHECK(err[0] <= f1_limit, "%s /%s/ F1 err %.1f%%", s.who, v.name, err[0]);
      CHECK(err[1] <= 5.0, "%s /%s/ F2 err %.1f%%", s.who, v.name, err[1]);
      CHECK(err[2] <= 8.0, "%s /%s/ F3 err %.1f%%", s.who, v.name, err[2]);
    }
  }
}

void test_streaming_matches_offline() {
  std::printf("streaming: live pitch (100 ms lag) vs offline\n");
  auto x = harmonic_source(180.0, 1.0);
  normalise(x);
  vd_pitch* p = vd_pitch_create(kSr, 50, 600, 10);
  std::vector<vd_pitch_frame> out(200);
  int n = 0;
  for (size_t i = 0; i < x.size(); i += 512) {  // 512-sample callbacks
    const int len = int(std::min<size_t>(512, x.size() - i));
    n += vd_pitch_process(p, x.data() + i, len, out.data() + n, 200 - n);
  }
  n += vd_pitch_flush(p, out.data() + n, 200 - n);
  vd_pitch_destroy(p);
  const auto off = analyse(x);
  CHECK(size_t(n) == off.size(), "frame count live %d vs offline %zu", n,
        off.size());
  int diff = 0;
  for (int i = 0; i < n && size_t(i) < off.size(); ++i)
    if (std::fabs(out[i].f0_hz - off[i].f0_hz) > 0.01f * off[i].f0_hz + 0.01f)
      ++diff;
  std::printf("  %d frames, %d differ by >1%%\n", n, diff);
  CHECK(diff <= n / 50, "%d frames differ", diff);

  // formant streaming in small chunks gives the same frames as offline
  vd_formant* fm = vd_formant_create(kSr, 5500);
  std::vector<vd_formant_frame> fo(200);
  int nf = 0;
  for (size_t i = 0; i < x.size(); i += 333) {
    const int len = int(std::min<size_t>(333, x.size() - i));
    nf += vd_formant_process(fm, x.data() + i, len, fo.data() + nf, 200 - nf);
  }
  nf += vd_formant_flush(fm, fo.data() + nf, 200 - nf);
  vd_formant_destroy(fm);
  CHECK(size_t(nf) == off.size(), "formant frames %d vs %zu", nf, off.size());
}

}  // namespace

int main() {
  test_notes();
  test_pitch_sines_and_pulses();
  test_unvoiced();
  test_formants();
  test_streaming_matches_offline();
  std::printf("\n%d checks, %d failed\n", g_checks, g_failed);
  return g_failed == 0 ? 0 : 1;
}
