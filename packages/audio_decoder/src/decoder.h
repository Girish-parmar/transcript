// Decodes audio files with the decoders built into Android and Windows.
#pragma once

#include <stdint.h>

#if defined(_WIN32)
#define AD_API extern "C" __declspec(dllexport)
#else
#define AD_API extern "C" __attribute__((visibility("default")))
#endif

enum ad_status {
  AD_OK = 0,
  AD_UNSUPPORTED = -1,  // Not a readable audio file.
  AD_NO_AUDIO = -2,     // Readable, but contains no sound.
  AD_NO_MEMORY = -3,
  AD_NO_MEDIA_COMPONENTS = -4,  // Windows without its media features.
};

// Decodes the file at a UTF-8 path to 16 kHz mono samples in [-1, 1]. On AD_OK,
// *samples must be released with ad_free.
AD_API int32_t ad_decode(const char* path, float** samples, int64_t* count);
AD_API void ad_free(void* samples);
