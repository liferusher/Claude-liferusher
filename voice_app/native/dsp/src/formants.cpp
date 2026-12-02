// Formant estimation following Praat's "To Formant (burg)":
//   resample to 2 x max_formant, pre-emphasis from 50 Hz, Gaussian window of
//   50 ms (Praat "window length" 0.025 s is half the physical window), Burg
//   LPC of order 10 (5 formants), polynomial roots, keep 50 Hz < f <
//   max_formant - 50 Hz. Reports F1..F3, then a 5-frame running median.
// Frame centres coincide with the pitch frames so results can be joined.
#include <algorithm>
#include <cmath>
#include <deque>
#include <vector>

#include "internal.hpp"
#include "voicedsp.h"

namespace {

using vd::kPi;

constexpr double kHalfWindowSec = 0.025;
constexpr int kLpcOrder = 10;          // 2 x 5 formants, Praat default
constexpr double kPreEmphasisHz = 50.0;
constexpr double kMinRms = 1e-4;
constexpr int kMedian = 5;
constexpr int kHalfTaps = 16;
// Poles wider than this are not formants: LPC uses them to model overall
// spectral tilt. Praat's raw Formant object keeps them (its tracker later
// discards them); we drop them before assigning F1..F3. Real formant
// bandwidths are typically < 400 Hz, even in breathy voice < 600 Hz.
constexpr double kMaxBandwidthHz = 700.0;

double median_of(std::vector<double>& v) {
  if (v.empty()) return NAN;
  std::sort(v.begin(), v.end());
  const size_t n = v.size();
  return n % 2 ? v[n / 2] : 0.5 * (v[n / 2 - 1] + v[n / 2]);
}

}  // namespace

struct vd_formant {
  int sr;
  double max_formant, fs_out;
  size_t hop, centre0, half_in, margin_in, n_out;
  std::vector<float> buf;
  size_t buf_start = 0;
  size_t total_in = 0;
  size_t next_frame = 0;
  std::deque<vd_formant_frame> raw;  // un-smoothed frames awaiting median
  size_t raw_first = 0;              // frame index of raw.front()
  size_t next_emit = 0;

  std::vector<double> seg, win, a, wk1, wk2, aold, tmp;
  std::vector<std::complex<double>> roots;

  vd_formant(int sample_rate, double maxf)
      : sr(sample_rate), max_formant(maxf), fs_out(2.0 * maxf),
        hop(vd::hop_samples(sample_rate)),
        centre0(vd::pitch_frame_len(sample_rate) / 2),
        half_in(size_t(std::ceil(kHalfWindowSec * sample_rate))),
        margin_in(size_t(std::ceil(kHalfTaps * sample_rate / (2.0 * maxf))) + 2),
        n_out(size_t(std::lround(2.0 * kHalfWindowSec * 2.0 * maxf))) {
    seg.resize(n_out);
    vd::gaussian_window_praat(n_out, win);
    buf.reserve(8 * (half_in + margin_in));
  }

  void reset() {
    buf.clear();
    buf_start = total_in = next_frame = raw_first = next_emit = 0;
    raw.clear();
  }

  vd_formant_frame analyse(size_t frame) {
    vd_formant_frame f;
    const size_t centre = frame * hop + centre0;
    f.t = double(centre) / sr;
    for (int k = 0; k < VD_N_FORMANTS; ++k) f.f[k] = f.bw[k] = NAN;

    // energy gate on the input samples under the window
    const long lo = long(centre) - long(half_in);
    double e = 0.0;
    size_t cnt = 0;
    for (long i = std::max<long>(lo, long(buf_start));
         i < long(centre + half_in) && size_t(i) < buf_start + buf.size(); ++i) {
      const double v = buf[size_t(i) - buf_start];
      e += v * v;
      ++cnt;
    }
    if (cnt == 0 || std::sqrt(e / double(cnt)) < kMinRms) return f;

    // resample the windowed region; t0 relative to buf[0]
    const double t0 = (double(lo) - double(buf_start)) / sr;
    vd::resample_segment(buf.data(), buf.size(), sr, fs_out, t0, n_out,
                         seg.data(), 0.95, kHalfTaps);
    // pre-emphasis (backwards, as Praat does), then Gaussian window
    const double pe = std::exp(-2.0 * kPi * kPreEmphasisHz / fs_out);
    for (size_t i = n_out - 1; i > 0; --i) seg[i] -= pe * seg[i - 1];
    for (size_t i = 0; i < n_out; ++i) seg[i] *= win[i];

    if (!vd::burg_lpc(seg.data(), n_out, kLpcOrder, a, wk1, wk2, aold)) return f;
    vd::lpc_roots(a, roots);

    const double nyq = fs_out / 2.0;
    double fr[kLpcOrder], bw[kLpcOrder];
    int nf = 0;
    for (auto z : roots) {
      if (z.imag() < 0.0) continue;
      double r = std::abs(z);
      if (r > 1.0) r = 1.0 / r;  // reflect into the unit circle
      if (r <= 0.0) continue;
      const double freq = std::fabs(std::arg(z)) * nyq / kPi;
      if (freq < 50.0 || freq > max_formant - 50.0) continue;
      const double b = -std::log(r) * fs_out / kPi;
      if (b > kMaxBandwidthHz) continue;
      fr[nf] = freq;
      bw[nf] = b;
      ++nf;
    }
    // sort ascending by frequency
    for (int i = 1; i < nf; ++i)
      for (int j = i; j > 0 && fr[j] < fr[j - 1]; --j) {
        std::swap(fr[j], fr[j - 1]);
        std::swap(bw[j], bw[j - 1]);
      }
    for (int k = 0; k < VD_N_FORMANTS && k < nf; ++k) {
      f.f[k] = float(fr[k]);
      f.bw[k] = float(bw[k]);
    }
    return f;
  }

  // Median-smooth frame `idx` using whatever neighbours are in `raw`.
  vd_formant_frame smoothed(size_t idx) {
    const vd_formant_frame& c = raw[idx - raw_first];
    vd_formant_frame o = c;
    for (int k = 0; k < VD_N_FORMANTS; ++k) {
      if (std::isnan(c.f[k])) continue;
      tmp.clear();
      const size_t lo = idx >= size_t(kMedian / 2) ? idx - kMedian / 2 : 0;
      for (size_t j = std::max(lo, raw_first);
           j <= idx + kMedian / 2 && j < raw_first + raw.size(); ++j) {
        const float v = raw[j - raw_first].f[k];
        if (!std::isnan(v)) tmp.push_back(v);
      }
      o.f[k] = float(median_of(tmp));
    }
    return o;
  }

  int drain(vd_formant_frame* out, int max_out, bool final) {
    int written = 0;
    while (written < max_out && next_emit < raw_first + raw.size()) {
      if (!final && next_emit + kMedian / 2 >= raw_first + raw.size()) break;
      out[written++] = smoothed(next_emit);
      ++next_emit;
      // keep kMedian/2 frames of history before next_emit
      while (raw_first + kMedian / 2 < next_emit) {
        raw.pop_front();
        ++raw_first;
      }
    }
    return written;
  }

  int process(const float* x, int n, vd_formant_frame* out, int max_out,
              bool final) {
    if (n > 0) {
      buf.insert(buf.end(), x, x + n);
      total_in += size_t(n);
    }
    while (true) {
      const size_t centre = next_frame * hop + centre0;
      // a frame exists when its pitch frame fits in the input
      if (next_frame * hop + 2 * centre0 > total_in) break;
      // live: also wait for the formant window + filter margin
      if (!final && centre + half_in + margin_in > total_in) break;
      raw.push_back(analyse(next_frame));
      ++next_frame;
    }
    // drop samples no future frame needs
    const size_t need_from_c = next_frame * hop + centre0;
    const size_t need_from =
        need_from_c > half_in + margin_in ? need_from_c - half_in - margin_in : 0;
    if (need_from > buf_start) {
      const size_t drop = std::min(need_from - buf_start, buf.size());
      buf.erase(buf.begin(), buf.begin() + drop);
      buf_start += drop;
    }
    return drain(out, max_out, final);
  }
};

extern "C" {

VD_API vd_formant* vd_formant_create(int sample_rate, float max_formant_hz) {
  if (sample_rate < 8000 || max_formant_hz < 3000 ||
      2.0 * max_formant_hz > sample_rate)
    return nullptr;
  return new vd_formant(sample_rate, max_formant_hz);
}

VD_API int vd_formant_process(vd_formant* h, const float* x, int n,
                              vd_formant_frame* out, int max_out) {
  if (!h || !x || n < 0) return 0;
  return h->process(x, n, out, max_out, false);
}

VD_API int vd_formant_flush(vd_formant* h, vd_formant_frame* out, int max_out) {
  if (!h) return 0;
  return h->process(nullptr, 0, out, max_out, true);
}

VD_API void vd_formant_reset(vd_formant* h) {
  if (h) h->reset();
}

VD_API void vd_formant_destroy(vd_formant* h) { delete h; }

VD_API int vd_analyze_offline(const float* x, int n, int sample_rate,
                              float fmin_hz, float fmax_hz,
                              float max_formant_hz, vd_frame* out,
                              int max_out) {
  if (!x || n <= 0 || !out || max_out <= 0) return 0;
  vd_pitch* p = vd_pitch_create(sample_rate, fmin_hz, fmax_hz, -1);
  vd_formant* fm = vd_formant_create(sample_rate, max_formant_hz);
  if (!p || !fm) {
    vd_pitch_destroy(p);
    vd_formant_destroy(fm);
    return 0;
  }
  const int cap = vd_max_frames(n, sample_rate);
  std::vector<vd_pitch_frame> pf(size_t(cap) + 1);
  std::vector<vd_formant_frame> ff(size_t(cap) + 1);
  int np = vd_pitch_process(p, x, n, pf.data(), cap);
  np += vd_pitch_flush(p, pf.data() + np, cap - np);
  int nf = vd_formant_process(fm, x, n, ff.data(), cap);
  nf += vd_formant_flush(fm, ff.data() + nf, cap - nf);
  vd_pitch_destroy(p);
  vd_formant_destroy(fm);

  const int m = std::min(std::min(np, nf), max_out);
  for (int i = 0; i < m; ++i) {
    vd_frame& o = out[i];
    o.t = pf[i].t;
    o.f0_hz = pf[i].f0_hz;
    o.voiced_prob = pf[i].voiced_prob;
    const bool voiced = pf[i].f0_hz > 0.0f;
    for (int k = 0; k < VD_N_FORMANTS; ++k) {
      o.f[k] = voiced ? ff[i].f[k] : NAN;
      o.bw[k] = voiced ? ff[i].bw[k] : NAN;
    }
  }
  return m;
}

}  // extern "C"
