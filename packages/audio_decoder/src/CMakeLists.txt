cmake_minimum_required(VERSION 3.14)
project(audio_decoder_library LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

if(ANDROID)
  add_library(audio_decoder SHARED decoder_android.cpp)
  target_link_libraries(audio_decoder PRIVATE mediandk)
elseif(WIN32)
  add_library(audio_decoder SHARED decoder_windows.cpp)
  target_compile_definitions(audio_decoder PRIVATE NOMINMAX UNICODE)
  target_link_libraries(audio_decoder PRIVATE mfplat mfreadwrite mfuuid ole32 delayimp)
  target_link_options(audio_decoder PRIVATE /DELAYLOAD:mfplat.dll /DELAYLOAD:mfreadwrite.dll)
else()
  # Other systems only build the test of the shared resampler.
  enable_testing()
  add_executable(resampler_test resampler_test.cpp)
  add_test(NAME resampler_test COMMAND resampler_test)
endif()

if(TARGET audio_decoder)
  set_target_properties(audio_decoder PROPERTIES CXX_VISIBILITY_PRESET hidden)
endif()
