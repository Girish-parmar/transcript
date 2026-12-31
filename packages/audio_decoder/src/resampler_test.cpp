#include "resampler.h"

#include <cstdio>

// Returns the loudness (RMS) of a sine wave after conversion.
static double convert(int rate, int channels, double frequency, size_t chunk, size_t* length) {
  const double pi = std::acos(-1.0);
  std::vector<float> input;
  for (int i = 0; i < rate; i++) {
    for (int c = 0; c < channels; c++) {
      input.push_back(static_cast<float>(std::sin(2 * pi * frequency * i / rate)));
    }
  }
  Resampler resampler(rate, channels);
  for (size_t i = 0; i < static_cast<size_t>(rate); i += chunk) {
    resampler.add(&input[i * channels], std::min(chunk, static_cast<size_t>(rate) - i));
  }
  resampler.finish();
  const std::vector<float>& output = resampler.output();
  *length = output.size();
  double error = 0, power = 0;
  for (size_t i = 200; i + 200 < output.size(); i++) {
    const double expected = std::sin(2 * pi * frequency * i / Resampler::kOutputRate);
    error += (output[i] - expected) * (output[i] - expected);
    power += output[i] * output[i];
  }
  const double n = static_cast<double>(output.size() - 400);
  return frequency < 8000 ? std::sqrt(error / n) : std::sqrt(power / n);
}

int main() {
  int failures = 0;
  for (int rate : {8000, 11025, 16000, 22050, 24000, 32000, 44100, 48000, 96000}) {
    for (size_t chunk : {size_t{1}, size_t{7}, size_t{1152}, size_t{1000000}}) {
      size_t length = 0;
      // One second must stay one second, and a 1 kHz tone must stay the same tone.
      const double error = convert(rate, 2, 1000, chunk, &length);
      if (std::abs(static_cast<double>(length) - 16000) > 2 || error > 0.01) {
        std::printf("FAILED %d Hz, chunk %zu: length %zu, error %f\n", rate, chunk, length, error);
        failures++;
      }
    }
    if (rate >= 32000) {
      size_t length = 0;
      // 12 kHz does not fit in 16 kHz audio and must be removed.
      const double leaked = convert(rate, 1, 12000, 1152, &length);
      if (leaked > 0.01) {
        std::printf("FAILED %d Hz: 12 kHz tone leaked %f\n", rate, leaked);
        failures++;
      }
    }
  }
  // Half a second of 16 kHz mono, then half a second of 32 kHz stereo.
  Converter converter;
  const std::vector<float> first(8000, 0.25f), second(32000, 0.25f);
  converter.add(16000, 1, first.data(), 8000);
  converter.add(32000, 2, second.data(), 16000);
  const std::vector<float>& joined = converter.finish();
  if (joined.size() != 16000 || joined[4000] != 0.25f || std::abs(joined[12000] - 0.25f) > 0.001f) {
    std::printf("FAILED format change: length %zu\n", joined.size());
    failures++;
  }
  std::printf(failures ? "%d failures\n" : "resampler ok\n", failures);
  return failures ? 1 : 0;
}
