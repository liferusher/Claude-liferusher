// pYIN pitch tracking (Mauch & Dixon 2014, "pYIN: a fundamental frequency
// estimator using probabilistic threshold distributions").
//
// Per frame: YIN cumulative-mean-normalised difference (CMNDF) computed via
// FFT cross-correlation; 100 thresholds weighted by a Beta(2, 18) prior give a
// probability for each CMNDF trough. An HMM over 20-cent pitch bins x
// {voiced, unvoiced} is then decoded with Viterbi, either with a fixed lag
// (live) or over the whole clip (offline). The final F0 is the precise,
// parabolically interpolated candidate nearest the decoded bin, so accuracy
// is not limited by the bin width.
#include <algorithm>
#include <cmath>
#include <deque>
#include <limits>
#include <vector>

#include "internal.hpp"
#include "voicedsp.h"

namespace {

using vd::kPi;

constexpr int kThresholds = 100;
constexpr double kBetaA = 2.0, kBetaB = 18.0;
constexpr double kNoTroughProb = 0.01;   // pYIN "absolute minimum" prior
constexpr double kBinCents = 20.0;
constexpr double kMaxOctavesPerSec = 35.92;  // pYIN/librosa default
constexpr double kSwitchProb = 0.01;     // voiced <-> unvoiced per hop
constexpr double kMinRms = 1e-4;         // ~ -80 dBFS: treat as silence

struct Candidate {
  float f0;
  float prob;
};

struct FrameObs {
  double t;
  std::vector<Candidate> cands;
  double voiced_prob;
};

double beta_pdf(double x, double a, double b) {
  if (x <= 0.0 || x >= 1.0) return 0.0;
  const double lb = std::lgamma(a) + std::lgamma(b) - std::lgamma(a + b);
  return std::exp((a - 1) * std::log(x) + (b - 1) * std::log1p(-x) - lb);
}

}  // namespace

struct vd_pitch {
  int sr;
  double fmin, fmax;
  int lag;  // < 0 => offline
  size_t frame_len, win, hop, tau_min, tau_max;
  vd::Fft fft;
  std::vector<double> thr, thr_prior;

  // streaming input
  std::vector<float> buf;
  size_t buf_start = 0;   // absolute index of buf[0]
  size_t next_frame = 0;  // index of next frame to analyse

  // HMM
  int nbins;
  std::vector<double> bin_f;      // bin centre frequencies
  std::vector<double> log_trans;  // log transition weight by |delta bin|
  int band;
  std::vector<double> delta, delta_new;          // 2 * nbins log-probs
  std::deque<std::vector<unsigned short>> bp;    // back-pointers per frame
  std::deque<FrameObs> obs;                      // pending frames
  size_t emitted = 0;
  bool started = false;

  // scratch
  std::vector<std::complex<double>> A, B;
  std::vector<double> d, cmnd, cumsq, obs_lp;

  vd_pitch(int sample_rate, double lo, double hi, int lag_frames)
      : sr(sample_rate), fmin(lo), fmax(hi), lag(lag_frames),
        frame_len(vd::pitch_frame_len(sample_rate)),
        win(vd::pitch_win(sample_rate)),
        hop(vd::hop_samples(sample_rate)),
        tau_min(std::max<size_t>(2, size_t(std::floor(sample_rate / hi)))),
        tau_max(std::min(win - 1,
                         size_t(std::ceil(sample_rate / lo)))),
        fft(frame_len * 2) {
    // threshold prior
    thr.resize(kThresholds);
    thr_prior.resize(kThresholds);
    double s = 0.0;
    for (int i = 0; i < kThresholds; ++i) {
      thr[i] = (i + 1) / double(kThresholds);
      thr_prior[i] = beta_pdf(thr[i] - 0.5 / kThresholds, kBetaA, kBetaB);
      s += thr_prior[i];
    }
    for (auto& p : thr_prior) p /= s;
    // pitch bins
    const double semis = 12.0 * std::log2(fmax / fmin);
    nbins = int(std::ceil(semis * 100.0 / kBinCents)) + 1;
    bin_f.resize(nbins);
    for (int i = 0; i < nbins; ++i)
      bin_f[i] = fmin * std::pow(2.0, i * kBinCents / 1200.0);
    // triangular transition within max rate per hop
    const double max_st = kMaxOctavesPerSec * 12.0 * vd::kHopSeconds;
    band = std::max(1, int(std::lround(max_st * 100.0 / kBinCents)));
    log_trans.resize(band + 1);
    double tsum = 0.0;
    for (int k = -band; k <= band; ++k) tsum += double(band + 1 - std::abs(k));
    for (int k = 0; k <= band; ++k)
      log_trans[k] = std::log(double(band + 1 - k) / tsum);
    delta.assign(2 * nbins, 0.0);
    delta_new.assign(2 * nbins, 0.0);
    obs_lp.assign(2 * nbins, 0.0);
    A.resize(fft.size());
    B.resize(fft.size());
    d.resize(tau_max + 2);
    cmnd.resize(tau_max + 2);
    cumsq.resize(frame_len + 1);
    buf.reserve(frame_len * 4);
  }

  void reset() {
    buf.clear();
    buf_start = 0;
    next_frame = 0;
    bp.clear();
    obs.clear();
    emitted = 0;
    started = false;
  }

  // ---- per-frame YIN + candidate probabilities ---------------------------
  FrameObs analyse(const float* x, double t) {
    FrameObs o;
    o.t = t;
    o.voiced_prob = 0.0;
    double e = 0.0;
    cumsq[0] = 0.0;
    for (size_t i = 0; i < frame_len; ++i) {
      cumsq[i + 1] = cumsq[i] + double(x[i]) * x[i];
    }
    e = cumsq[frame_len];
    if (std::sqrt(e / frame_len) < kMinRms) return o;

    // r(tau) = sum_{j<win} x[j] x[j+tau]  via FFT
    const size_t N = fft.size();
    for (size_t i = 0; i < N; ++i) {
      A[i] = i < win ? double(x[i]) : 0.0;
      B[i] = i < frame_len ? double(x[i]) : 0.0;
    }
    fft.forward(A);
    fft.forward(B);
    for (size_t i = 0; i < N; ++i) {  // conj(A) * B, written out
      const double ar = A[i].real(), ai = A[i].imag();
      const double br = B[i].real(), bi = B[i].imag();
      A[i] = {ar * br + ai * bi, ar * bi - ai * br};
    }
    fft.inverse(A);
    // d(tau) = sum x[j]^2 + sum x[j+tau]^2 - 2 r(tau)
    const double e0 = cumsq[win];
    d[0] = 0.0;
    for (size_t tau = 1; tau <= tau_max + 1; ++tau) {
      const double et = cumsq[tau + win] - cumsq[tau];
      d[tau] = std::max(0.0, e0 + et - 2.0 * A[tau].real());
    }
    cmnd[0] = 1.0;
    double run = 0.0;
    for (size_t tau = 1; tau <= tau_max + 1; ++tau) {
      run += d[tau];
      cmnd[tau] = run > 0.0 ? d[tau] * double(tau) / run : 1.0;
    }
    // troughs (local minima) within [tau_min, tau_max]
    struct Trough { size_t tau; double val; };
    Trough troughs[512];
    int nt = 0;
    for (size_t tau = std::max<size_t>(tau_min, 1); tau <= tau_max && nt < 512;
         ++tau) {
      if (cmnd[tau] < cmnd[tau - 1] && cmnd[tau] <= cmnd[tau + 1])
        troughs[nt++] = {tau, cmnd[tau]};
    }
    if (nt == 0) return o;
    double probs[512] = {0};
    int global_min = 0;
    for (int i = 1; i < nt; ++i)
      if (troughs[i].val < troughs[global_min].val) global_min = i;
    for (int k = 0; k < kThresholds; ++k) {
      int pick = -1;
      for (int i = 0; i < nt; ++i)
        if (troughs[i].val < thr[k]) { pick = i; break; }
      if (pick >= 0) probs[pick] += thr_prior[k];
      else probs[global_min] += thr_prior[k] * kNoTroughProb;
    }
    for (int i = 0; i < nt; ++i) {
      if (probs[i] <= 0.0) continue;
      const size_t tau = troughs[i].tau;
      // parabolic interpolation on the CMNDF
      const double a = cmnd[tau - 1], b = cmnd[tau], c = cmnd[tau + 1];
      const double den = a - 2.0 * b + c;
      double shift = den != 0.0 ? 0.5 * (a - c) / den : 0.0;
      shift = std::clamp(shift, -0.5, 0.5);
      const double f0 = double(sr) / (double(tau) + shift);
      if (f0 < fmin * 0.97 || f0 > fmax * 1.03) continue;
      o.cands.push_back({float(f0), float(probs[i])});
      o.voiced_prob += probs[i];
    }
    o.voiced_prob = std::min(1.0, o.voiced_prob);
    return o;
  }

  int bin_of(double f) const {
    const int b = int(std::lround(1200.0 * std::log2(f / fmin) / kBinCents));
    return std::clamp(b, 0, nbins - 1);
  }

  // ---- HMM ---------------------------------------------------------------
  void observation(const FrameObs& o) {
    const double floor_lp = std::log(1e-12);
    for (int i = 0; i < nbins; ++i) obs_lp[i] = 0.0;
    for (const auto& c : o.cands) obs_lp[bin_of(c.f0)] += c.prob;
    for (int i = 0; i < nbins; ++i)
      obs_lp[i] = obs_lp[i] > 0.0 ? std::log(obs_lp[i]) : floor_lp;
    const double uv = std::max(1e-12, (1.0 - o.voiced_prob) / nbins);
    for (int i = 0; i < nbins; ++i) obs_lp[nbins + i] = std::log(uv);
  }

  void step(const FrameObs& o) {
    observation(o);
    std::vector<unsigned short> ptr(2 * nbins);
    if (!started) {
      const double init = -std::log(2.0 * nbins);
      for (int s = 0; s < 2 * nbins; ++s) {
        delta[s] = init + obs_lp[s];
        ptr[s] = (unsigned short)s;
      }
      started = true;
    } else {
      const double ls = std::log(kSwitchProb), lk = std::log(1.0 - kSwitchProb);
      for (int cls = 0; cls < 2; ++cls) {
        for (int b = 0; b < nbins; ++b) {
          double best = -std::numeric_limits<double>::infinity();
          int arg = 0;
          const int lo = std::max(0, b - band), hi = std::min(nbins - 1, b + band);
          for (int src_cls = 0; src_cls < 2; ++src_cls) {
            const double lc = src_cls == cls ? lk : ls;
            const double* dsrc = &delta[src_cls * nbins];
            for (int k = lo; k <= hi; ++k) {
              const double v = dsrc[k] + log_trans[std::abs(k - b)] + lc;
              if (v > best) { best = v; arg = src_cls * nbins + k; }
            }
          }
          delta_new[cls * nbins + b] = best + obs_lp[cls * nbins + b];
          ptr[cls * nbins + b] = (unsigned short)arg;
        }
      }
      // renormalise to avoid drift
      const double mx = *std::max_element(delta_new.begin(), delta_new.end());
      for (int s = 0; s < 2 * nbins; ++s) delta[s] = delta_new[s] - mx;
    }
    bp.push_back(std::move(ptr));
    obs.push_back(o);
  }

  vd_pitch_frame make_frame(const FrameObs& o, int state) const {
    vd_pitch_frame f;
    f.t = o.t;
    f.voiced_prob = float(o.voiced_prob);
    f.f0_hz = 0.0f;
    if (state < nbins) {
      // choose the strongest candidate within +-1 bin of the decoded state;
      // fall back to the bin centre
      double best_p = -1.0, best_f = bin_f[state];
      for (const auto& c : o.cands) {
        if (std::abs(bin_of(c.f0) - state) <= 1 && c.prob > best_p) {
          best_p = c.prob;
          best_f = c.f0;
        }
      }
      f.f0_hz = float(best_f);
    }
    return f;
  }

  int best_state() const {
    return int(std::max_element(delta.begin(), delta.end()) - delta.begin());
  }

  // Emit the oldest pending frame by backtracking from the current best.
  int emit_oldest(vd_pitch_frame* out) {
    int s = best_state();
    for (size_t i = bp.size() - 1; i > 0; --i) s = bp[i][s];
    out[0] = make_frame(obs.front(), s);
    bp.pop_front();
    obs.pop_front();
    ++emitted;
    return 1;
  }

  int emit_all(vd_pitch_frame* out, int max_out) {
    const int n = int(obs.size());
    if (n == 0) return 0;
    std::vector<int> path(n);
    int s = best_state();
    for (int i = n - 1; i >= 0; --i) {
      path[i] = s;
      if (i > 0) s = bp[i][s];
    }
    const int m = std::min(n, max_out);
    for (int i = 0; i < m; ++i) out[i] = make_frame(obs[i], path[i]);
    bp.clear();
    obs.clear();
    emitted += n;
    return m;
  }

  int process(const float* x, int n, vd_pitch_frame* out, int max_out) {
    buf.insert(buf.end(), x, x + n);
    int written = 0;
    while (true) {
      const size_t start = next_frame * hop;
      if (start + frame_len > buf_start + buf.size()) break;
      const double t = (double(start) + 0.5 * double(frame_len)) / sr;
      step(analyse(&buf[start - buf_start], t));
      ++next_frame;
      if (lag >= 0 && int(obs.size()) > lag && written < max_out)
        written += emit_oldest(out + written);
    }
    // drop consumed samples
    const size_t keep_from = next_frame * hop;
    if (keep_from > buf_start) {
      const size_t drop = std::min(keep_from - buf_start, buf.size());
      buf.erase(buf.begin(), buf.begin() + drop);
      buf_start += drop;
    }
    return written;
  }
};

extern "C" {

VD_API vd_pitch* vd_pitch_create(int sample_rate, float fmin_hz, float fmax_hz,
                                 int lag_frames) {
  if (sample_rate < 8000 || fmin_hz <= 0 || fmax_hz <= fmin_hz) return nullptr;
  return new vd_pitch(sample_rate, fmin_hz, fmax_hz, lag_frames);
}

VD_API int vd_pitch_process(vd_pitch* h, const float* x, int n,
                            vd_pitch_frame* out, int max_out) {
  if (!h || !x || n < 0) return 0;
  return h->process(x, n, out, max_out);
}

VD_API int vd_pitch_flush(vd_pitch* h, vd_pitch_frame* out, int max_out) {
  if (!h) return 0;
  return h->emit_all(out, max_out);
}

VD_API void vd_pitch_reset(vd_pitch* h) {
  if (h) h->reset();
}

VD_API void vd_pitch_destroy(vd_pitch* h) { delete h; }

}  // extern "C"
