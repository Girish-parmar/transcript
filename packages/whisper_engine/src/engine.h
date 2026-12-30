// Small C API over whisper.cpp, called from Dart (FFI) and tool/engine_test.
#pragma once

#include <stdint.h>

#if defined(_WIN32)
#define WE_API __declspec(dllexport)
#else
#define WE_API __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C" {
#endif

typedef struct we_engine we_engine;

enum we_status {
  WE_OK = 0,
  WE_CANCELLED = 1,
  WE_ERROR = -1,
};

// Loads a ggml model (UTF-8 path). Returns NULL on failure.
WE_API we_engine* we_load(const char* model_path);
WE_API void we_free(we_engine* engine);

// Transcribes 16 kHz mono samples in [-1, 1]. Blocks until finished.
// language: "hi", "en", or "auto" (picks whichever of those two scores higher).
// threads: 0 picks a default for this device.
WE_API int32_t we_transcribe(we_engine* engine, const float* samples,
                             int32_t sample_count, const char* language,
                             int32_t threads);

// Returns "hi" or "en", judged from the first 30 seconds, or NULL on failure.
WE_API const char* we_detect_language(we_engine* engine, const float* samples,
                                      int32_t sample_count, int32_t threads);

// Safe to call from another thread while we_transcribe is running.
WE_API int32_t we_progress(const we_engine* engine);  // 0-100
WE_API void we_cancel(we_engine* engine);

// Results of the last we_transcribe call. Pointers stay valid until the next one.
WE_API const char* we_language(const we_engine* engine);
WE_API int32_t we_segment_count(const we_engine* engine);
WE_API int64_t we_segment_start_ms(const we_engine* engine, int32_t index);
WE_API int64_t we_segment_end_ms(const we_engine* engine, int32_t index);
WE_API const char* we_segment_text(const we_engine* engine, int32_t index);

// Given Whisper's scores for the two supported languages, returns "hi" or "en".
WE_API const char* we_pick_language(float hindi_score, float english_score);

#ifdef __cplusplus
}
#endif
