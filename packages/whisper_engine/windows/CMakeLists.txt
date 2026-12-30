cmake_minimum_required(VERSION 3.14)

project(whisper_engine_plugin LANGUAGES CXX)

add_subdirectory("${CMAKE_CURRENT_SOURCE_DIR}/../src" "${CMAKE_CURRENT_BINARY_DIR}/shared")

# Flutter copies these next to the app's .exe.
set(whisper_engine_bundled_libraries "")
foreach(target ${WHISPER_ENGINE_TARGETS})
  list(APPEND whisper_engine_bundled_libraries "$<TARGET_FILE:${target}>")
endforeach()
set(whisper_engine_bundled_libraries ${whisper_engine_bundled_libraries} PARENT_SCOPE)
