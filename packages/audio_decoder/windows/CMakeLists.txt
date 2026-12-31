cmake_minimum_required(VERSION 3.14)

project(audio_decoder_plugin LANGUAGES CXX)

add_subdirectory("${CMAKE_CURRENT_SOURCE_DIR}/../src" "${CMAKE_CURRENT_BINARY_DIR}/shared")

set(audio_decoder_bundled_libraries $<TARGET_FILE:audio_decoder> PARENT_SCOPE)
