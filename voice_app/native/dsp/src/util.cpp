#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>

#include "internal.hpp"
#include "voicedsp.h"

namespace vd {

size_t next_pow2(size_t n) {
  size_t p = 1;
  while (p < n) p <<= 1;
  return p;
}

Fft::Fft(size_t n) : n_(n), rev_(n), tw_(n / 2) {
  int bits = 0;
  while ((size_t(1) << bits) < n) ++bits;
  for (size_t i = 0; i < n; ++i) {
    size_t r = 0;
    for (int b = 0; b < bits; ++b)
      if (i & (size_t(1) << b)) r |= size_t(1) << (bits - 1 - b);
    rev_[i] = r;
  }
  for (size_t k = 0; k < n / 2; ++k)
    tw_[k] = std::polar(1.0, -2.0 * kPi * double(k) / double(n));
}

void Fft::run(std::vector<std::complex<double>>& a, bool inv) const {
  for (size_t i = 0; i < n_; ++i)
    if (i < rev_[i]) std::swap(a[i], a[rev_[i]]);
  for (size_t len = 2; len <= n_; len <<= 1) {
    const size_t half = len / 2, step = n_ / len;
    for (size_t i = 0; i < n_; i += len) {
      for (size_t j = 0; j < half; ++j) {
        // manual complex multiply: avoids the slow NaN/Inf-checking
        // __muldc3 path that std::complex uses without -ffast-math
        const double wr = tw_[j * step].real();
        const double wi = inv ? -tw_[j * step].imag() : tw_[j * step].imag();
        const double xr = a[i + j + half].real(), xi = a[i + j + half].imag();
        const double vr = xr * wr - xi * wi, vi = xr * wi + xi * wr;
        const double ur = a[i + j].real(), ui = a[i + j].imag();
        a[i + j] = {ur + vr, ui + vi};
        a[i + j + half] = {ur - vr, ui - vi};
      }
    }
  }
  if (inv) {
    const double k = 1.0 / double(n_);
    for (auto& v : a) v = {v.real() * k, v.imag() * k};
  }
}

namespace {
// Tabulated Hann-windowed sinc kernel, keyed by (fc, half width), sampled at
// kKernelRes points per input sample and linearly interpolated.
constexpr int kKernelRes = 512;
struct KernelTable {
  double fc = -1.0, half_width = -1.0;
  std::vector<double> v;
};
thread_local KernelTable g_kernel;

const KernelTable& kernel_for(double fc, double half_width) {
  KernelTable& k = g_kernel;
  if (k.fc == fc && k.half_width == half_width) return k;
  k.fc = fc;
  k.half_width = half_width;
  const size_t n = size_t(std::ceil(half_width * kKernelRes)) + 2;
  k.v.assign(n, 0.0);
  for (size_t i = 0; i < n; ++i) {
    const double d = double(i) / kKernelRes;
    if (d > half_width) break;
    const double xs = kPi * fc * d;
    const double sinc = xs < 1e-12 ? 1.0 : std::sin(xs) / xs;
    const double win = 0.5 + 0.5 * std::cos(kPi * d / half_width);
    k.v[i] = fc * sinc * win;
  }
  return k;
}
}  // namespace

void resample_segment(const float* in, size_t n_in, double fs_in,
                      double fs_out, double t0, size_t n_out, double* out,
                      double cutoff, int half_taps_out) {
  // Low-pass at cutoff * fs_out / 2 (when downsampling); Hann-windowed sinc.
  const double ratio = fs_out < fs_in ? fs_out / fs_in : 1.0;
  const double fc = cutoff * ratio;  // in input-Nyquist units
  const double half_width_in = double(half_taps_out) / ratio;  // in samples
  const KernelTable& kt = kernel_for(fc, half_width_in);
  const double* tab = kt.v.data();
  const size_t tab_n = kt.v.size() - 1;
  for (size_t k = 0; k < n_out; ++k) {
    const double pos = (t0 + double(k) / fs_out) * fs_in;  // input index
    const long lo = std::max(0L, long(std::ceil(pos - half_width_in)));
    const long hi =
        std::min(long(n_in) - 1, long(std::floor(pos + half_width_in)));
    double acc = 0.0;
    for (long i = lo; i <= hi; ++i) {
      const double u = std::fabs(double(i) - pos) * kKernelRes;
      const size_t j = size_t(u);
      if (j >= tab_n) continue;
      const double fr = u - double(j);
      acc += double(in[i]) * (tab[j] + fr * (tab[j + 1] - tab[j]));
    }
    out[k] = acc;
  }
}

void gaussian_window_praat(size_t n, std::vector<double>& w) {
  // Praat Sound_to_Formant: imid = 0.5 * (n + 1), edge = exp(-12),
  // w[i] = (exp(-48 (i - imid)^2 / (n + 1)^2) - edge) / (1 - edge), i = 1..n
  w.resize(n);
  const double imid = 0.5 * double(n + 1);
  const double edge = std::exp(-12.0);
  const double np1 = double(n + 1);
  for (size_t i = 1; i <= n; ++i) {
    const double d = double(i) - imid;
    w[i - 1] = (std::exp(-48.0 * d * d / (np1 * np1)) - edge) / (1.0 - edge);
  }
}

bool burg_lpc(const double* x, size_t n, int m, std::vector<double>& a,
              std::vector<double>& wk1, std::vector<double>& wk2,
              std::vector<double>& aold) {
  if (n < size_t(m) + 2) return false;
  a.assign(m, 0.0);
  wk1.assign(n, 0.0);
  wk2.assign(n, 0.0);
  aold.assign(m, 0.0);
  double p = 0.0;
  for (size_t j = 0; j < n; ++j) p += x[j] * x[j];
  if (p <= 0.0) return false;
  wk1[0] = x[0];
  wk2[n - 2] = x[n - 1];
  for (size_t j = 1; j < n - 1; ++j) {
    wk1[j] = x[j];
    wk2[j - 1] = x[j];
  }
  for (int k = 0; k < m; ++k) {
    double num = 0.0, denom = 0.0;
    for (size_t j = 0; j < n - 1 - size_t(k); ++j) {
      num += wk1[j] * wk2[j];
      denom += wk1[j] * wk1[j] + wk2[j] * wk2[j];
    }
    if (denom <= 0.0) return false;
    a[k] = 2.0 * num / denom;
    for (int i = 0; i < k; ++i) a[i] = aold[i] - a[k] * aold[k - 1 - i];
    if (k == m - 1) break;
    for (int i = 0; i <= k; ++i) aold[i] = a[i];
    for (size_t j = 0; j < n - 2 - size_t(k); ++j) {
      wk1[j] -= aold[k] * wk2[j];
      wk2[j] = wk2[j + 1] - aold[k] * wk1[j + 1];
    }
  }
  return true;
}

bool lpc_roots(const std::vector<double>& a,
               std::vector<std::complex<double>>& roots) {
  using C = std::complex<double>;
  const int m = int(a.size());
  // p(z) = z^m + c1 z^(m-1) + ... + cm with c_k = -a[k-1]
  std::vector<double> c(m + 1);
  c[0] = 1.0;
  for (int k = 1; k <= m; ++k) c[k] = -a[k - 1];
  auto eval = [&](C z, C& dp) {
    C p = c[0];
    dp = 0.0;
    for (int k = 1; k <= m; ++k) {
      dp = dp * z + p;
      p = p * z + c[k];
    }
    return p;
  };
  roots.resize(m);
  for (int i = 0; i < m; ++i)  // spread start points, avoid symmetry
    roots[i] = std::polar(0.9, 2.0 * kPi * (i + 0.25) / m);
  bool converged = false;
  for (int it = 0; it < 500 && !converged; ++it) {
    converged = true;
    for (int i = 0; i < m; ++i) {
      C dp;
      const C p = eval(roots[i], dp);
      if (std::abs(dp) == 0.0) continue;
      const C ratio = p / dp;
      C sum = 0.0;
      for (int j = 0; j < m; ++j)
        if (j != i) sum += 1.0 / (roots[i] - roots[j]);
      const C step = ratio / (1.0 - ratio * sum);
      roots[i] -= step;
      if (std::abs(step) > 1e-12 * (1.0 + std::abs(roots[i]))) converged = false;
    }
  }
  for (int i = 0; i < m; ++i)  // Newton polish
    for (int it = 0; it < 3; ++it) {
      C dp;
      const C p = eval(roots[i], dp);
      if (std::abs(dp) > 0.0) roots[i] -= p / dp;
    }
  return converged;
}

}  // namespace vd

extern "C" {

VD_API double vd_hz_to_semitones(double hz, double ref_hz) {
  if (hz <= 0.0 || ref_hz <= 0.0) return NAN;
  return 12.0 * std::log2(hz / ref_hz);
}

VD_API int vd_hz_to_note(double hz, char* name, float* cents) {
  static const char* kNames[12] = {"C",  "C#", "D",  "D#", "E",  "F",
                                   "F#", "G",  "G#", "A",  "A#", "B"};
  if (hz <= 0.0) {
    if (name) name[0] = '\0';
    if (cents) *cents = NAN;
    return -1;
  }
  const double midi = 69.0 + 12.0 * std::log2(hz / 440.0);
  int n = int(std::floor(midi + 0.5));
  if (cents) *cents = float((midi - n) * 100.0);
  if (name) {
    const int pc = ((n % 12) + 12) % 12;
    const int octave = int(std::floor(n / 12.0)) - 1;
    std::snprintf(name, 8, "%s%d", kNames[pc], std::clamp(octave, -9, 99));
  }
  return n;
}

VD_API int vd_max_frames(int n, int sample_rate) {
  if (n <= 0 || sample_rate <= 0) return 0;
  const int hop = int(std::lround(sample_rate * vd::kHopSeconds));
  return n / hop + 2;
}

}  // extern "C"
