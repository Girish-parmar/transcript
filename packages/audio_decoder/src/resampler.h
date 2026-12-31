// Mixes interleaved audio down to mono and converts it to 16 kHz.
#pragma once

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <numeric>
#include <vector>

#include "decoder.h"

class Resampler {
 public:
  static constexpr int kOutputRate = 16000;

  static bool supports(int rate, int channels) {
    return rate >= 4000 && rate <= 384000 && channels >= 1 && channels <= 32;
  }

  Resampler(int rate, int channels) : channels_(channels) {
    const int divisor = std::gcd(rate, kOutputRate);
    up_ = kOutputRate / divisor;
    down_ = rate / divisor;
    if (up_ == down_) return;
    // Windowed-sinc low-pass filter. When reducing the rate, it removes sounds
    // above 8 kHz, which would otherwise fold back as noise.
    const double cutoff = std::min(1.0, static_cast<double>(kOutputRate) / rate) * 0.94;
    half_ = static_cast<int>(std::ceil(24 / cutoff));
    filters_.resize(static_cast<size_t>(up_) * 2 * half_);
    const double pi = std::acos(-1.0);
    for (int phase = 0; phase < up_; phase++) {
      float* filter = &filters_[static_cast<size_t>(phase) * 2 * half_];
      double sum = 0;
      for (int i = 0; i < 2 * half_; i++) {
        const double x = i - half_ + 1 - static_cast<double>(phase) / up_;
        const double angle = pi * x * cutoff;
        const double sinc = std::abs(angle) < 1e-9 ? 1 : std::sin(angle) / angle;
        const double window = 0.5 + 0.5 * std::cos(pi * x / half_);
        filter[i] = static_cast<float>(sinc * window);
        sum += filter[i];
      }
      for (int i = 0; i < 2 * half_; i++) filter[i] = static_cast<float>(filter[i] / sum);
    }
    input_.assign(half_ - 1, 0.0f);  // Silence before the first sample.
  }

  void add(const float* interleaved, size_t frames) {
    received_ = received_ || frames > 0;
    std::vector<float>& target = up_ == down_ ? output_ : input_;
    for (size_t frame = 0; frame < frames; frame++) {
      float sum = 0;
      for (int channel = 0; channel < channels_; channel++) sum += *interleaved++;
      target.push_back(sum / channels_);
    }
    if (up_ != down_) process();
  }

  // Call once after the last add.
  void finish() {
    if (up_ == down_ || !received_) return;
    input_.insert(input_.end(), half_, 0.0f);
    process();
  }

  const std::vector<float>& output() const { return output_; }

 private:
  void process() {
    size_t start = skip_;
    while (start + 2 * half_ <= input_.size()) {
      const float* filter = &filters_[static_cast<size_t>(phase_) * 2 * half_];
      float sum = 0;
      for (int i = 0; i < 2 * half_; i++) sum += input_[start + i] * filter[i];
      output_.push_back(sum);
      phase_ += down_;
      start += phase_ / up_;
      phase_ %= up_;
    }
    // A step can land beyond the audio received so far.
    const size_t used = std::min(start, input_.size());
    skip_ = start - used;
    input_.erase(input_.begin(), input_.begin() + used);
  }

  int channels_;
  bool received_ = false;
  int up_ = 1;
  int down_ = 1;
  int half_ = 0;
  int phase_ = 0;
  size_t skip_ = 0;  // Input still to be dropped once it arrives.
  std::vector<float> filters_;
  std::vector<float> input_;
  std::vector<float> output_;
};

// Joins decoded audio into one 16 kHz mono result, even if its format changes on
// the way. Decoders do this at the start of some AAC files: the real rate is only
// known once decoding begins.
class Converter {
 public:
  // Returns false if the format is not supported.
  bool add(int rate, int channels, const float* interleaved, size_t frames) {
    if (!Resampler::supports(rate, channels)) return false;
    if (!resampler_ || rate != rate_ || channels != channels_) {
      flush();
      resampler_ = std::make_unique<Resampler>(rate, channels);
      rate_ = rate;
      channels_ = channels;
    }
    resampler_->add(interleaved, frames);
    return true;
  }

  // Call once after the last add.
  const std::vector<float>& finish() {
    flush();
    return output_;
  }

 private:
  void flush() {
    if (!resampler_) return;
    resampler_->finish();
    const std::vector<float>& part = resampler_->output();
    output_.insert(output_.end(), part.begin(), part.end());
    resampler_.reset();
  }

  int rate_ = 0;
  int channels_ = 0;
  std::unique_ptr<Resampler> resampler_;
  std::vector<float> output_;
};

// Copies the result into memory that can be handed to Dart.
inline int32_t export_samples(const std::vector<float>& output, float** samples, int64_t* count) {
  if (output.empty()) return AD_NO_AUDIO;
  *samples = static_cast<float*>(std::malloc(output.size() * sizeof(float)));
  if (!*samples) return AD_NO_MEMORY;
  std::memcpy(*samples, output.data(), output.size() * sizeof(float));
  *count = static_cast<int64_t>(output.size());
  return AD_OK;
}
