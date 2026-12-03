#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint voicedsp_ffi.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'voicedsp_ffi'
  s.version          = '0.0.1'
  s.summary          = 'Voice analysis (pitch, formants) for voice_app.'
  s.description      = <<-DESC
Voice analysis (pitch, formants) for voice_app.
                       DESC
  s.homepage         = 'https://github.com/liferusher/Claude-liferusher'
  s.license          = { :type => 'Proprietary' }
  s.author           = { 'voice_app' => 'n/a' }

  # Podspecs cannot reference files outside the pod, so Classes/ holds one
  # forwarder .cpp per file in voice_app/native/dsp/src (one file per
  # translation unit, because the sources use file-local names).
  s.source           = { :path => '.' }
  s.source_files = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform = :ios, '15.0'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386',
    'CLANG_CXX_LANGUAGE_STANDARD' => 'c++17',
    'HEADER_SEARCH_PATHS' => '"$(PODS_TARGET_SRCROOT)/../../../native/dsp/include"',
  }
  s.library = 'c++'
  s.swift_version = '5.0'
end
