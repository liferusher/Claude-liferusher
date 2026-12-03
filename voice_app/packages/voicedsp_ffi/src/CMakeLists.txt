# Builds the shared voicedsp library for Android from the validated sources
# in voice_app/native/dsp (the same code the Praat validation tests).
cmake_minimum_required(VERSION 3.16)
project(voicedsp_ffi_library LANGUAGES CXX)

set(VD_BUILD_TESTS OFF CACHE BOOL "" FORCE)
add_subdirectory(${CMAKE_CURRENT_SOURCE_DIR}/../../../native/dsp
                 ${CMAKE_CURRENT_BINARY_DIR}/voicedsp)

if(ANDROID)
  # Support Android 15+ 16 KB page size devices.
  target_link_options(voicedsp PRIVATE "-Wl,-z,max-page-size=16384")
endif()
