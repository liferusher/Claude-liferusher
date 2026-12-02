/*
 * voicedsp: voice analysis core for voice_app.
 *
 * Plain C API so it can be called from Dart (dart:ffi), Python (ctypes) and
 * native code alike. Conventions (see .claude/skills/voice-dsp/SKILL.md):
 *   - input audio: mono float32 in [-1, 1]
 *   - analysis hop: 10 ms; frame times are frame centres in seconds
 *   - frequencies in Hz; unvoiced F0 = 0; missing formants = NaN
 *   - handles are not thread-safe; use one handle per thread
 */
#ifndef VOICEDSP_H
#define VOICEDSP_H

#ifdef __cplusplus
extern "C" {
#endif

#if defined(_WIN32)
#define VD_API __declspec(dllexport)
#else
#define VD_API __attribute__((visibility("default")))
#endif

#define VD_N_FORMANTS 3

typedef struct {
  double t;          /* frame centre, seconds since stream start */
  float f0_hz;       /* 0 when unvoiced */
  float voiced_prob; /* 0..1, probability mass of pitch candidates */
} vd_pitch_frame;

typedef struct {
  double t;
  float f[VD_N_FORMANTS];  /* F1..F3 in Hz, NaN when not found */
  float bw[VD_N_FORMANTS]; /* bandwidths in Hz, NaN when not found */
} vd_formant_frame;

typedef struct {
  double t;
  float f0_hz;
  float voiced_prob;
  float f[VD_N_FORMANTS]; /* NaN on unvoiced frames */
  float bw[VD_N_FORMANTS];
} vd_frame;

/* ---- Pitch: pYIN with HMM/Viterbi smoothing ---------------------------- */

typedef struct vd_pitch vd_pitch;

/* lag_frames: how many frames the decoder waits before committing a frame.
 * 10 (= 100 ms) is a good live setting; a negative value means "offline":
 * nothing is emitted until vd_pitch_flush, which decodes the whole clip. */
VD_API vd_pitch* vd_pitch_create(int sample_rate, float fmin_hz, float fmax_hz,
                                 int lag_frames);
/* Feeds n samples; writes up to max_out finished frames; returns count. */
VD_API int vd_pitch_process(vd_pitch* h, const float* x, int n,
                            vd_pitch_frame* out, int max_out);
/* Emits all remaining frames (end of stream). */
VD_API int vd_pitch_flush(vd_pitch* h, vd_pitch_frame* out, int max_out);
VD_API void vd_pitch_reset(vd_pitch* h);
VD_API void vd_pitch_destroy(vd_pitch* h);

/* ---- Formants: Praat-style Burg LPC ------------------------------------ */

typedef struct vd_formant vd_formant;

/* max_formant_hz: ceiling of the formant search, 5000 for larger vocal
 * tracts, 5500 for smaller ones (Praat convention). */
VD_API vd_formant* vd_formant_create(int sample_rate, float max_formant_hz);
VD_API int vd_formant_process(vd_formant* h, const float* x, int n,
                              vd_formant_frame* out, int max_out);
VD_API int vd_formant_flush(vd_formant* h, vd_formant_frame* out, int max_out);
VD_API void vd_formant_reset(vd_formant* h);
VD_API void vd_formant_destroy(vd_formant* h);

/* ---- Whole-clip convenience -------------------------------------------- */

/* Runs pitch (offline decoding) and formants over a complete clip; formants
 * are NaN on unvoiced frames. Returns the number of frames written. */
VD_API int vd_analyze_offline(const float* x, int n, int sample_rate,
                              float fmin_hz, float fmax_hz,
                              float max_formant_hz, vd_frame* out, int max_out);

/* Upper bound on frames produced for n samples (for buffer sizing). */
VD_API int vd_max_frames(int n, int sample_rate);

/* ---- Units -------------------------------------------------------------- */

VD_API double vd_hz_to_semitones(double hz, double ref_hz);
/* name must hold at least 8 chars, e.g. "A4", "C#3". Returns MIDI number,
 * or -1 for hz <= 0. cents in [-50, 50). */
VD_API int vd_hz_to_note(double hz, char* name, float* cents);

#ifdef __cplusplus
}
#endif
#endif /* VOICEDSP_H */
