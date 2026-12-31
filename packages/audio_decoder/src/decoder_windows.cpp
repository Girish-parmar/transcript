#include <windows.h>

#include <mfapi.h>
#include <mfidl.h>
#include <mfreadwrite.h>
#include <wrl/client.h>

#include <cstdio>
#include <memory>
#include <new>
#include <string>

#include "decoder.h"
#include "resampler.h"

using Microsoft::WRL::ComPtr;

namespace {

constexpr DWORD kAudio = static_cast<DWORD>(MF_SOURCE_READER_FIRST_AUDIO_STREAM);

// "N" editions of Windows and some servers come without these. They are loaded
// on first use (see CMakeLists.txt), so the rest of the app still starts.
bool has_media_components() {
  for (const wchar_t* name : {L"mfplat.dll", L"mfreadwrite.dll"}) {
    if (!LoadLibraryExW(name, nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32)) return false;
  }
  return true;
}

bool failed(HRESULT result, const char* step) {
  if (FAILED(result)) {
    std::fprintf(stderr, "audio_decoder: %s failed: 0x%08lX\n", step,
                 static_cast<unsigned long>(result));
  }
  return FAILED(result);
}

struct MediaFoundation {
  MediaFoundation()
      : com(CoInitializeEx(nullptr, COINIT_MULTITHREADED)),
        started(MFStartup(MF_VERSION, MFSTARTUP_LITE)) {}
  ~MediaFoundation() {
    if (SUCCEEDED(started)) MFShutdown();
    if (SUCCEEDED(com)) CoUninitialize();
  }
  const HRESULT com;
  const HRESULT started;
};

bool read_format(IMFSourceReader* reader, UINT32* rate, UINT32* channels) {
  ComPtr<IMFMediaType> type;
  return SUCCEEDED(reader->GetCurrentMediaType(kAudio, &type)) &&
         SUCCEEDED(type->GetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, rate)) &&
         SUCCEEDED(type->GetUINT32(MF_MT_AUDIO_NUM_CHANNELS, channels)) &&
         Resampler::supports(static_cast<int>(*rate), static_cast<int>(*channels));
}

int32_t decode(const char* path, float** samples, int64_t* count) {
  const int size = MultiByteToWideChar(CP_UTF8, 0, path, -1, nullptr, 0);
  std::wstring wide(size, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, path, -1, &wide[0], size);

  if (!has_media_components()) return AD_NO_MEDIA_COMPONENTS;
  const MediaFoundation media_foundation;
  if (failed(media_foundation.started, "start")) return AD_NO_MEDIA_COMPONENTS;
  ComPtr<IMFSourceReader> reader;
  if (failed(MFCreateSourceReaderFromURL(wide.c_str(), nullptr, &reader), "open")) {
    return AD_UNSUPPORTED;
  }
  reader->SetStreamSelection(static_cast<DWORD>(MF_SOURCE_READER_ALL_STREAMS), FALSE);
  if (FAILED(reader->SetStreamSelection(kAudio, TRUE))) return AD_UNSUPPORTED;

  ComPtr<IMFMediaType> wanted;
  if (FAILED(MFCreateMediaType(&wanted)) ||
      FAILED(wanted->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Audio)) ||
      FAILED(wanted->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_Float)) ||
      failed(reader->SetCurrentMediaType(kAudio, nullptr, wanted.Get()), "choose decoder")) {
    return AD_UNSUPPORTED;
  }
  UINT32 rate = 0, channels = 0;
  if (!read_format(reader.Get(), &rate, &channels)) return AD_UNSUPPORTED;
  Resampler resampler(static_cast<int>(rate), static_cast<int>(channels));

  while (true) {
    DWORD flags = 0;
    ComPtr<IMFSample> sample;
    if (failed(reader->ReadSample(kAudio, 0, nullptr, &flags, nullptr, &sample), "read") ||
        (flags & MF_SOURCE_READERF_ERROR)) {
      return AD_UNSUPPORTED;
    }
    if (flags & MF_SOURCE_READERF_CURRENTMEDIATYPECHANGED) {
      // Files that change format halfway are rare; refuse rather than distort.
      UINT32 new_rate = 0, new_channels = 0;
      if (!read_format(reader.Get(), &new_rate, &new_channels) || new_rate != rate ||
          new_channels != channels) {
        return AD_UNSUPPORTED;
      }
    }
    if (sample) {
      ComPtr<IMFMediaBuffer> buffer;
      BYTE* data = nullptr;
      DWORD length = 0;
      if (FAILED(sample->ConvertToContiguousBuffer(&buffer)) ||
          FAILED(buffer->Lock(&data, nullptr, &length))) {
        return AD_UNSUPPORTED;
      }
      try {
        resampler.add(reinterpret_cast<const float*>(data), length / (sizeof(float) * channels));
      } catch (...) {
        buffer->Unlock();
        throw;
      }
      buffer->Unlock();
    }
    if (flags & MF_SOURCE_READERF_ENDOFSTREAM) break;
  }
  resampler.finish();
  return export_samples(resampler.output(), samples, count);
}

}  // namespace

int32_t ad_decode(const char* path, float** samples, int64_t* count) {
  try {
    return decode(path, samples, count);
  } catch (const std::bad_alloc&) {
    return AD_NO_MEMORY;
  }
}

void ad_free(void* samples) { std::free(samples); }
