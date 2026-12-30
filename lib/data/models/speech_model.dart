/// A multilingual Whisper model the user can download.
///
/// Sizes and checksums are those published at
/// https://huggingface.co/ggerganov/whisper.cpp. The q8_0 versions are used
/// because they run several times faster than q5_0 (see docs/ENGINE_TEST.md).
enum SpeechModel {
  fast(
    fileName: 'ggml-base-q8_0.bin',
    bytes: 81768585,
    sha256: 'c577b9a86e7e048a0b7eada054f4dd79a56bbfa911fbdacf900ac5b567cbb7d9',
  ),
  balanced(
    fileName: 'ggml-small-q8_0.bin',
    bytes: 264464607,
    sha256: '49c8fb02b65e6049d5fa6c04f81f53b867b5ec9540406812c643f177317f779f',
  ),
  accurate(
    fileName: 'ggml-large-v3-turbo-q8_0.bin',
    bytes: 874188075,
    sha256: '317eb69c11673c9de1e1f0d459b253999804ec71ac4c23c17ecf5fbe24e259a1',
  );

  const SpeechModel({
    required this.fileName,
    required this.bytes,
    required this.sha256,
  });

  final String fileName;
  final int bytes;
  final String sha256;

  int get megabytes => (bytes / 1000000).round();

  Uri get url => Uri.https(
    'huggingface.co',
    '/ggerganov/whisper.cpp/resolve/main/$fileName',
  );
}
