// Hand-written dart:ffi bindings for native/dsp/include/voicedsp.h.
// Keep in sync with the header: struct layouts must match exactly.
// ignore_for_file: camel_case_types, non_constant_identifier_names
import 'dart:ffi';

const int vdNFormants = 3;

final class vd_pitch_frame extends Struct {
  @Double()
  external double t;
  @Float()
  external double f0_hz;
  @Float()
  external double voiced_prob;
}

final class vd_formant_frame extends Struct {
  @Double()
  external double t;
  @Array(vdNFormants)
  external Array<Float> f;
  @Array(vdNFormants)
  external Array<Float> bw;
}

final class vd_pitch extends Opaque {}

final class vd_formant extends Opaque {}

class VoiceDspBindings {
  VoiceDspBindings(DynamicLibrary lib)
    : pitchCreate = lib
          .lookupFunction<
            Pointer<vd_pitch> Function(Int32, Float, Float, Int32),
            Pointer<vd_pitch> Function(int, double, double, int)
          >('vd_pitch_create'),
      pitchProcess = lib
          .lookupFunction<
            Int32 Function(
              Pointer<vd_pitch>,
              Pointer<Float>,
              Int32,
              Pointer<vd_pitch_frame>,
              Int32,
            ),
            int Function(
              Pointer<vd_pitch>,
              Pointer<Float>,
              int,
              Pointer<vd_pitch_frame>,
              int,
            )
          >('vd_pitch_process'),
      pitchFlush = lib
          .lookupFunction<
            Int32 Function(Pointer<vd_pitch>, Pointer<vd_pitch_frame>, Int32),
            int Function(Pointer<vd_pitch>, Pointer<vd_pitch_frame>, int)
          >('vd_pitch_flush'),
      pitchReset = lib
          .lookupFunction<
            Void Function(Pointer<vd_pitch>),
            void Function(Pointer<vd_pitch>)
          >('vd_pitch_reset'),
      pitchDestroy = lib
          .lookupFunction<
            Void Function(Pointer<vd_pitch>),
            void Function(Pointer<vd_pitch>)
          >('vd_pitch_destroy'),
      formantCreate = lib
          .lookupFunction<
            Pointer<vd_formant> Function(Int32, Float),
            Pointer<vd_formant> Function(int, double)
          >('vd_formant_create'),
      formantProcess = lib
          .lookupFunction<
            Int32 Function(
              Pointer<vd_formant>,
              Pointer<Float>,
              Int32,
              Pointer<vd_formant_frame>,
              Int32,
            ),
            int Function(
              Pointer<vd_formant>,
              Pointer<Float>,
              int,
              Pointer<vd_formant_frame>,
              int,
            )
          >('vd_formant_process'),
      formantFlush = lib
          .lookupFunction<
            Int32 Function(
              Pointer<vd_formant>,
              Pointer<vd_formant_frame>,
              Int32,
            ),
            int Function(Pointer<vd_formant>, Pointer<vd_formant_frame>, int)
          >('vd_formant_flush'),
      formantReset = lib
          .lookupFunction<
            Void Function(Pointer<vd_formant>),
            void Function(Pointer<vd_formant>)
          >('vd_formant_reset'),
      formantDestroy = lib
          .lookupFunction<
            Void Function(Pointer<vd_formant>),
            void Function(Pointer<vd_formant>)
          >('vd_formant_destroy'),
      hzToNote = lib
          .lookupFunction<
            Int32 Function(Double, Pointer<Uint8>, Pointer<Float>),
            int Function(double, Pointer<Uint8>, Pointer<Float>)
          >('vd_hz_to_note'),
      hzToSemitones = lib
          .lookupFunction<
            Double Function(Double, Double),
            double Function(double, double)
          >('vd_hz_to_semitones');

  final Pointer<vd_pitch> Function(int, double, double, int) pitchCreate;
  final int Function(
    Pointer<vd_pitch>,
    Pointer<Float>,
    int,
    Pointer<vd_pitch_frame>,
    int,
  )
  pitchProcess;
  final int Function(Pointer<vd_pitch>, Pointer<vd_pitch_frame>, int)
  pitchFlush;
  final void Function(Pointer<vd_pitch>) pitchReset;
  final void Function(Pointer<vd_pitch>) pitchDestroy;
  final Pointer<vd_formant> Function(int, double) formantCreate;
  final int Function(
    Pointer<vd_formant>,
    Pointer<Float>,
    int,
    Pointer<vd_formant_frame>,
    int,
  )
  formantProcess;
  final int Function(Pointer<vd_formant>, Pointer<vd_formant_frame>, int)
  formantFlush;
  final void Function(Pointer<vd_formant>) formantReset;
  final void Function(Pointer<vd_formant>) formantDestroy;
  final int Function(double, Pointer<Uint8>, Pointer<Float>) hzToNote;
  final double Function(double, double) hzToSemitones;
}
