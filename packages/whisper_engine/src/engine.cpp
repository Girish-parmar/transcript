#include "engine.h"

#include <algorithm>
#include <atomic>
#include <cstring>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#include "ggml-backend.h"
#include "whisper.h"

#if defined(_WIN32)
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#else
#include <dlfcn.h>
#endif

struct we_engine {
  whisper_context* context = nullptr;
  std::atomic<int32_t> progress{0};
  std::atomic<bool> cancelled{false};
  std::string language;
};

namespace {

// Folder holding this library; the per-CPU backends are installed next to it.
std::string library_directory() {
#if defined(_WIN32)
  HMODULE module = nullptr;
  if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
                              GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                          reinterpret_cast<LPCWSTR>(&we_load), &module)) {
    return "";
  }
  std::wstring path(32768, L'\0');
  path.resize(GetModuleFileNameW(module, &path[0], static_cast<DWORD>(path.size())));
  path = path.substr(0, path.find_last_of(L"\\/"));
  const int size = WideCharToMultiByte(CP_UTF8, 0, path.data(), static_cast<int>(path.size()),
                                       nullptr, 0, nullptr, nullptr);
  std::string result(size, '\0');
  WideCharToMultiByte(CP_UTF8, 0, path.data(), static_cast<int>(path.size()), &result[0], size,
                      nullptr, nullptr);
  return result;
#else
  Dl_info info;
  if (!dladdr(reinterpret_cast<const void*>(&we_load), &info) || !info.dli_fname) return "";
  const std::string path = info.dli_fname;
  const size_t slash = path.find_last_of('/');
  return slash == std::string::npos ? "" : path.substr(0, slash);
#endif
}

void load_backends() {
  static std::once_flag once;
  std::call_once(once, [] {
    const std::string directory = library_directory();
    ggml_backend_load_all_from_path(directory.empty() ? nullptr : directory.c_str());
  });
}

// More threads than fast cores slows phones down, so stay at 4 there.
int default_threads() {
  const int cores = std::max(1, static_cast<int>(std::thread::hardware_concurrency()));
#if defined(__ANDROID__)
  return std::min(4, cores);
#else
  return cores <= 4 ? cores : std::min(8, std::max(4, cores / 2));
#endif
}

}  // namespace

we_engine* we_load(const char* model_path) {
  load_backends();
  // whisper.cpp assumes a CPU backend exists; without one it would crash.
  if (!ggml_backend_dev_by_type(GGML_BACKEND_DEVICE_TYPE_CPU)) return nullptr;
  whisper_context_params params = whisper_context_default_params();
  params.use_gpu = false;
  whisper_context* context = whisper_init_from_file_with_params(model_path, params);
  if (!context) return nullptr;
  // English-only models cannot transcribe Hindi.
  if (!whisper_is_multilingual(context)) {
    whisper_free(context);
    return nullptr;
  }
  auto* engine = new we_engine();
  engine->context = context;
  return engine;
}

void we_free(we_engine* engine) {
  if (!engine) return;
  whisper_free(engine->context);
  delete engine;
}

const char* we_pick_language(float hindi_score, float english_score) {
  return hindi_score >= english_score ? "hi" : "en";
}

const char* we_detect_language(we_engine* engine, const float* samples, int32_t sample_count,
                               int32_t threads) {
  if (threads <= 0) threads = default_threads();
  std::vector<float> scores(whisper_lang_max_id() + 1, 0.0f);
  if (whisper_pcm_to_mel(engine->context, samples, sample_count, threads) != 0 ||
      whisper_lang_auto_detect(engine->context, 0, threads, scores.data()) < 0) {
    return nullptr;
  }
  return we_pick_language(scores[whisper_lang_id("hi")], scores[whisper_lang_id("en")]);
}

int32_t we_transcribe(we_engine* engine, const float* samples, int32_t sample_count,
                      const char* language, int32_t threads) {
  engine->progress = 0;
  engine->cancelled = false;
  if (threads <= 0) threads = default_threads();

  if (std::strcmp(language, "auto") == 0) {
    const char* detected = we_detect_language(engine, samples, sample_count, threads);
    if (!detected) return engine->cancelled ? WE_CANCELLED : WE_ERROR;
    engine->language = detected;
  } else if (std::strcmp(language, "hi") == 0 || std::strcmp(language, "en") == 0) {
    engine->language = language;
  } else {
    return WE_ERROR;
  }
  if (engine->cancelled) return WE_CANCELLED;

  whisper_full_params params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
  params.n_threads = threads;
  params.language = engine->language.c_str();
  params.no_context = true;  // Avoids one bad passage being repeated in later ones.
  params.print_progress = false;
  params.print_timestamps = false;
  params.progress_callback = [](whisper_context*, whisper_state*, int progress, void* data) {
    static_cast<we_engine*>(data)->progress = progress;
  };
  params.progress_callback_user_data = engine;
  params.abort_callback = [](void* data) {
    return static_cast<we_engine*>(data)->cancelled.load();
  };
  params.abort_callback_user_data = engine;

  const int result = whisper_full(engine->context, params, samples, sample_count);
  if (engine->cancelled) return WE_CANCELLED;
  if (result != 0) return WE_ERROR;
  engine->progress = 100;
  return WE_OK;
}

int32_t we_progress(const we_engine* engine) { return engine->progress; }
void we_cancel(we_engine* engine) { engine->cancelled = true; }
const char* we_language(const we_engine* engine) { return engine->language.c_str(); }

int32_t we_segment_count(const we_engine* engine) {
  return whisper_full_n_segments(engine->context);
}
// whisper.cpp reports times in units of 10 ms.
int64_t we_segment_start_ms(const we_engine* engine, int32_t index) {
  return whisper_full_get_segment_t0(engine->context, index) * 10;
}
int64_t we_segment_end_ms(const we_engine* engine, int32_t index) {
  return whisper_full_get_segment_t1(engine->context, index) * 10;
}
const char* we_segment_text(const we_engine* engine, int32_t index) {
  return whisper_full_get_segment_text(engine->context, index);
}
