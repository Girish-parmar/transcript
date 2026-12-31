#include <fcntl.h>
#include <media/NdkMediaCodec.h>
#include <media/NdkMediaExtractor.h>
#include <sys/stat.h>
#include <unistd.h>

#include <memory>
#include <new>
#include <string>

#include "decoder.h"
#include "resampler.h"

namespace {

// Values of android.media.AudioFormat.ENCODING_*.
enum Encoding { kPcm16 = 2, kPcm8 = 3, kPcmFloat = 4, kPcm24 = 21, kPcm32 = 22 };

int bytes_per_sample(int encoding) {
  switch (encoding) {
    case kPcm16: return 2;
    case kPcm8: return 1;
    case kPcm24: return 3;
    case kPcmFloat:
    case kPcm32: return 4;
    default: return 0;
  }
}

float read_sample(const uint8_t* data, int encoding) {
  switch (encoding) {
    case kPcm8: return (data[0] - 128) / 128.0f;
    case kPcm16: {
      int16_t value;
      std::memcpy(&value, data, 2);
      return value / 32768.0f;
    }
    case kPcm24: {
      const uint32_t value = (static_cast<uint32_t>(data[0]) << 8) |
                             (static_cast<uint32_t>(data[1]) << 16) |
                             (static_cast<uint32_t>(data[2]) << 24);
      return static_cast<int32_t>(value) / 2147483648.0f;
    }
    case kPcm32: {
      int32_t value;
      std::memcpy(&value, data, 4);
      return value / 2147483648.0f;
    }
    default: {
      float value;
      std::memcpy(&value, data, 4);
      return value;
    }
  }
}

struct File {
  explicit File(const char* path) : descriptor(open(path, O_RDONLY | O_CLOEXEC)) {}
  ~File() {
    if (descriptor >= 0) close(descriptor);
  }
  const int descriptor;
};

using Extractor = std::unique_ptr<AMediaExtractor, decltype(&AMediaExtractor_delete)>;
using Codec = std::unique_ptr<AMediaCodec, decltype(&AMediaCodec_delete)>;
using Format = std::unique_ptr<AMediaFormat, decltype(&AMediaFormat_delete)>;

int32_t decode(const char* path, float** samples, int64_t* count) {
  const File file(path);
  struct stat info;
  if (file.descriptor < 0 || fstat(file.descriptor, &info) != 0) return AD_UNSUPPORTED;
  const Extractor extractor(AMediaExtractor_new(), AMediaExtractor_delete);
  if (AMediaExtractor_setDataSourceFd(extractor.get(), file.descriptor, 0, info.st_size) !=
      AMEDIA_OK) {
    return AD_UNSUPPORTED;
  }

  Format format(nullptr, AMediaFormat_delete);
  std::string type;
  const size_t tracks = AMediaExtractor_getTrackCount(extractor.get());
  for (size_t i = 0; i < tracks; i++) {
    Format track(AMediaExtractor_getTrackFormat(extractor.get(), i), AMediaFormat_delete);
    const char* mime = nullptr;
    if (AMediaFormat_getString(track.get(), AMEDIAFORMAT_KEY_MIME, &mime) &&
        std::strncmp(mime, "audio/", 6) == 0) {
      type = mime;
      AMediaExtractor_selectTrack(extractor.get(), i);
      format = std::move(track);
      break;
    }
  }
  if (!format) return AD_UNSUPPORTED;

  const Codec codec(AMediaCodec_createDecoderByType(type.c_str()), AMediaCodec_delete);
  if (!codec ||
      AMediaCodec_configure(codec.get(), format.get(), nullptr, nullptr, 0) != AMEDIA_OK ||
      AMediaCodec_start(codec.get()) != AMEDIA_OK) {
    return AD_UNSUPPORTED;
  }

  int32_t rate = 0, channels = 0, encoding = kPcm16;
  const auto read_format = [&](AMediaFormat* source) {
    AMediaFormat_getInt32(source, AMEDIAFORMAT_KEY_SAMPLE_RATE, &rate);
    AMediaFormat_getInt32(source, AMEDIAFORMAT_KEY_CHANNEL_COUNT, &channels);
    AMediaFormat_getInt32(source, "pcm-encoding", &encoding);
  };
  read_format(format.get());

  std::unique_ptr<Resampler> resampler;
  std::vector<float> converted;
  bool input_done = false;
  int idle = 0;
  while (true) {
    if (!input_done) {
      const ssize_t index = AMediaCodec_dequeueInputBuffer(codec.get(), 10000);
      if (index >= 0) {
        size_t capacity = 0;
        uint8_t* buffer = AMediaCodec_getInputBuffer(codec.get(), index, &capacity);
        const ssize_t size = AMediaExtractor_readSampleData(extractor.get(), buffer, capacity);
        if (size < 0) {
          AMediaCodec_queueInputBuffer(codec.get(), index, 0, 0, 0,
                                       AMEDIACODEC_BUFFER_FLAG_END_OF_STREAM);
          input_done = true;
        } else {
          AMediaCodec_queueInputBuffer(codec.get(), index, 0, size,
                                       AMediaExtractor_getSampleTime(extractor.get()), 0);
          AMediaExtractor_advance(extractor.get());
        }
      }
    }

    AMediaCodecBufferInfo output;
    const ssize_t index = AMediaCodec_dequeueOutputBuffer(codec.get(), &output, 10000);
    if (index == AMEDIACODEC_INFO_TRY_AGAIN_LATER) {
      // A broken file can leave the decoder waiting forever.
      if (++idle > 500) return AD_UNSUPPORTED;
      continue;
    }
    idle = 0;
    if (index == AMEDIACODEC_INFO_OUTPUT_FORMAT_CHANGED) {
      const Format changed(AMediaCodec_getOutputFormat(codec.get()), AMediaFormat_delete);
      const int32_t old_rate = rate, old_channels = channels;
      read_format(changed.get());
      // Files that change format halfway are rare; refuse rather than distort.
      if (resampler && (rate != old_rate || channels != old_channels)) return AD_UNSUPPORTED;
      continue;
    }
    if (index == AMEDIACODEC_INFO_OUTPUT_BUFFERS_CHANGED) continue;
    if (index < 0) return AD_UNSUPPORTED;

    if (output.size > 0) {
      const int width = bytes_per_sample(encoding);
      if (width == 0 || !Resampler::supports(rate, channels)) return AD_UNSUPPORTED;
      if (!resampler) resampler = std::make_unique<Resampler>(rate, channels);
      size_t capacity = 0;
      const uint8_t* data =
          AMediaCodec_getOutputBuffer(codec.get(), index, &capacity) + output.offset;
      const size_t frames = output.size / (width * channels);
      converted.resize(frames * channels);
      for (size_t i = 0; i < converted.size(); i++) {
        converted[i] = read_sample(data + i * width, encoding);
      }
      resampler->add(converted.data(), frames);
    }
    AMediaCodec_releaseOutputBuffer(codec.get(), index, false);
    if (output.flags & AMEDIACODEC_BUFFER_FLAG_END_OF_STREAM) break;
  }
  AMediaCodec_stop(codec.get());
  if (!resampler) return AD_NO_AUDIO;
  resampler->finish();
  return export_samples(resampler->output(), samples, count);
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
