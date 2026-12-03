# voicedsp_ffi

Dart bindings for the C++ voice analysis library in `../../native/dsp`.
Android builds it via `src/CMakeLists.txt`; iOS compiles it via the
forwarders in `ios/Classes`. Host tests load `build/dsp/libvoicedsp.so`
(build it first with CMake, see the repository README).
