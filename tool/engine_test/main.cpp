// Usage: engine_test <model> <threads> <language>... < list-of-files
// Languages: hi, en, auto, or detect (reports the language Auto would choose).
// Files are raw 16-bit 16 kHz mono PCM. Prints one tab-separated line per result:
// file, requested language, language used, seconds of audio, seconds taken, text.
#include <chrono>
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <iterator>
#include <string>
#include <vector>

#include "engine.h"

int main(int argc, char** argv) {
  if (argc < 4) {
    std::cerr << "usage: engine_test <model> <threads> <language>... < files\n";
    return 2;
  }
  we_engine* engine = we_load(argv[1]);
  if (!engine) {
    std::cerr << "could not load " << argv[1] << "\n";
    return 1;
  }
  std::string path;
  while (std::getline(std::cin, path)) {
    std::ifstream file(path, std::ios::binary);
    const std::vector<char> bytes((std::istreambuf_iterator<char>(file)), {});
    if (bytes.empty()) {
      std::cerr << "could not read " << path << "\n";
      return 1;
    }
    std::vector<float> samples(bytes.size() / 2);
    for (size_t i = 0; i < samples.size(); i++) {
      const auto low = static_cast<unsigned char>(bytes[2 * i]);
      const auto high = static_cast<unsigned char>(bytes[2 * i + 1]);
      samples[i] = static_cast<int16_t>(low | (high << 8)) / 32768.0f;
    }
    for (int i = 3; i < argc; i++) {
      const auto start = std::chrono::steady_clock::now();
      const bool detect_only = std::string(argv[i]) == "detect";
      const char* detected = nullptr;
      if (detect_only) {
        detected = we_detect_language(engine, samples.data(), static_cast<int32_t>(samples.size()),
                                      std::atoi(argv[2]));
        if (!detected) {
          std::cerr << "language detection failed for " << path << "\n";
          return 1;
        }
      } else if (we_transcribe(engine, samples.data(), static_cast<int32_t>(samples.size()), argv[i],
                        std::atoi(argv[2])) != WE_OK) {
        std::cerr << "transcription failed for " << path << "\n";
        return 1;
      }
      const std::chrono::duration<double> taken = std::chrono::steady_clock::now() - start;
      std::string text;
      for (int s = 0; !detect_only && s < we_segment_count(engine); s++) text += we_segment_text(engine, s);
      for (char& c : text) {
        if (c == '\t' || c == '\n' || c == '\r') c = ' ';
      }
      std::cout << path << '\t' << argv[i] << '\t' 
                << (detect_only ? detected : we_language(engine)) << '\t'
                << samples.size() / 16000.0 << '\t' << taken.count() << '\t' << text << std::endl;
    }
  }
  we_free(engine);
}
