// Internal helpers shared by the pitch and formant analysers. Not part of
// the public C API.
#pragma once

#include <complex>
#include <cstddef>
#include <vector>

namespace vd {

constexpr double kPi = 3.14159265358979323846;
constexpr double kHopSeconds = 0.010;

// In-place iterative radix-2 FFT for a fixed power-of-two size.
class Fft {
 public:
  explicit Fft(size_t n);
  size_t size() const { return n_; }
  void forward(std::vector<std::complex<double>>& a) const { run(a, false); }
  void inverse(std::vector<std::complex<double>>& a) const { run(a, true); }

 private:
  void run(std::vector<std::complex<double>>& a, bool inv) const;
  size_t n_;
  std::vector<size_t> rev_;
  std::vector<std::complex<double>> tw_;
};

size_t next_pow2(size_t n);

// Pitch analysis frame: YIN integration window of ~20-23 ms (power of two)
// and a frame twice that long. Frame i covers samples
// [i * hop, i * hop + frame_len); its centre (= its timestamp) is
// i * hop + frame_len / 2. The formant analyser uses the same centres.
inline size_t pitch_win(int sr) { return next_pow2(size_t(sr * 0.020 + 0.999)); }
inline size_t pitch_frame_len(int sr) { return 2 * pitch_win(sr); }
inline size_t hop_samples(int sr) { return size_t(sr * kHopSeconds + 0.5); }

// Windowed-sinc resampling of an arbitrary segment. Output sample k sits at
// input time t0 + k / fs_out (seconds relative to in[0]). Samples outside
// [0, n_in) are treated as zero. cutoff is in output-Nyquist units (0..1].
void resample_segment(const float* in, size_t n_in, double fs_in,
                      double fs_out, double t0, size_t n_out, double* out,
                      double cutoff = 0.95, int half_taps_out = 16);

// Praat's Gaussian window (sound-to-formant variant), length n.
void gaussian_window_praat(size_t n, std::vector<double>& w);

// Burg's method (Numerical Recipes memcof) of order m. Fills a[0..m-1] so
// that x[i] ~= sum_k a[k] * x[i-1-k]. Returns false on degenerate input.
bool burg_lpc(const double* x, size_t n, int m, std::vector<double>& a,
              std::vector<double>& wk1, std::vector<double>& wk2,
              std::vector<double>& aold);

// Roots of z^m - a0 z^(m-1) - ... - a(m-1) via Aberth-Ehrlich iteration
// with Newton polishing. roots must have size m.
bool lpc_roots(const std::vector<double>& a,
               std::vector<std::complex<double>>& roots);

}  // namespace vd
