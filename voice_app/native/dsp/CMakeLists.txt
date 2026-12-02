cmake_minimum_required(VERSION 3.16)
project(voicedsp LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

set(VD_SOURCES src/util.cpp src/pyin.cpp src/formants.cpp)

if(MSVC)
  set(VD_WARN /W4)
else()
  set(VD_WARN -Wall -Wextra -Wpedantic)
endif()

# Object library compiled once, linked into both static and shared targets.
add_library(voicedsp_obj OBJECT ${VD_SOURCES})
target_include_directories(voicedsp_obj PUBLIC include)
target_compile_options(voicedsp_obj PRIVATE ${VD_WARN})
set_target_properties(voicedsp_obj PROPERTIES CXX_VISIBILITY_PRESET hidden)

add_library(voicedsp_static STATIC $<TARGET_OBJECTS:voicedsp_obj>)
target_include_directories(voicedsp_static PUBLIC include)

# Shared library loaded by Dart FFI (and Python ctypes for validation).
add_library(voicedsp SHARED $<TARGET_OBJECTS:voicedsp_obj>)
target_include_directories(voicedsp PUBLIC include)

option(VD_BUILD_TESTS "Build unit tests" ON)
if(VD_BUILD_TESTS)
  enable_testing()
  add_executable(voicedsp_tests tests/test_main.cpp)
  target_link_libraries(voicedsp_tests PRIVATE voicedsp_static)
  target_compile_options(voicedsp_tests PRIVATE ${VD_WARN})
  add_test(NAME voicedsp_tests COMMAND voicedsp_tests)
endif()
