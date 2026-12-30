# Builds the engine library. Used by the Android and Windows plugins and by
# tool/engine_test.
cmake_minimum_required(VERSION 3.14)
project(whisper_engine_library LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

set(BUILD_SHARED_LIBS ON CACHE BOOL "" FORCE)
set(GGML_NATIVE OFF CACHE BOOL "" FORCE)
set(GGML_OPENMP OFF CACHE BOOL "" FORCE)
# One CPU backend per instruction set; the fastest supported one is picked when
# the app starts. A single build would be slow on new devices or crash on old ones.
set(GGML_BACKEND_DL ON CACHE BOOL "" FORCE)
set(GGML_CPU_ALL_VARIANTS ON CACHE BOOL "" FORCE)
set(WHISPER_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(WHISPER_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(WHISPER_BUILD_SERVER OFF CACHE BOOL "" FORCE)

# Keep every library in one folder so the engine finds its CPU backends.
if(NOT CMAKE_RUNTIME_OUTPUT_DIRECTORY)
  if(CMAKE_LIBRARY_OUTPUT_DIRECTORY)
    set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${CMAKE_LIBRARY_OUTPUT_DIRECTORY})
  else()
    set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin)
    set(CMAKE_LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin)
  endif()
endif()

set(WHISPER_DIR ${CMAKE_CURRENT_SOURCE_DIR}/../third_party/whisper.cpp)
if(NOT EXISTS ${WHISPER_DIR}/CMakeLists.txt)
  message(FATAL_ERROR "whisper.cpp is missing. Run: git submodule update --init")
endif()
add_subdirectory(${WHISPER_DIR} ${CMAKE_CURRENT_BINARY_DIR}/whisper.cpp EXCLUDE_FROM_ALL)

add_library(whisper_engine SHARED engine.cpp)
target_link_libraries(whisper_engine PRIVATE whisper ggml ${CMAKE_DL_LIBS})
set_target_properties(whisper_engine PROPERTIES CXX_VISIBILITY_PRESET hidden)

# The backends are loaded at run time, so nothing links to them: build and list
# them explicitly.
get_property(ggml_targets DIRECTORY ${WHISPER_DIR}/ggml/src PROPERTY BUILDSYSTEM_TARGETS)
list(FILTER ggml_targets INCLUDE REGEX "^ggml-cpu-")
set(WHISPER_ENGINE_BACKENDS "")
foreach(target ${ggml_targets})
  get_target_property(type ${target} TYPE)
  if(type STREQUAL "MODULE_LIBRARY")
    list(APPEND WHISPER_ENGINE_BACKENDS ${target})
  endif()
endforeach()
add_dependencies(whisper_engine ${WHISPER_ENGINE_BACKENDS})

set(WHISPER_ENGINE_TARGETS whisper_engine whisper ggml ggml-base ${WHISPER_ENGINE_BACKENDS})
get_directory_property(has_parent PARENT_DIRECTORY)
if(has_parent)
  set(WHISPER_ENGINE_TARGETS ${WHISPER_ENGINE_TARGETS} PARENT_SCOPE)
endif()
