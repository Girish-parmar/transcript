import 'package:flutter_test/flutter_test.dart';
import 'package:transcript/data/text/roman.dart';

void main() {
  void check(Map<String, String> examples) {
    for (final MapEntry(:key, :value) in examples.entries) {
      expect(toRoman(key), value, reason: key);
    }
  }

  test('sentences keep Latin words, numbers and punctuation', () {
    check({
      'कल १० बजे मीटिंग है, please फाइलों को check कर लेना।':
          'kal 10 baje meeting hai, please files ko check kar lena.',
      'नमस्ते, आप कैसे हैं?': 'namaste, aap kaise hain?',
      'Hello, world 5': 'Hello, world 5',
      '': '',
    });
  });

  test('leaves out sounds that are not spoken', () {
    check({
      'करना': 'karna',
      'समझना': 'samajhna',
      'सरकार': 'sarkar',
      'मतलब': 'matlab',
      'कमल': 'kamal',
      'मित्र': 'mitra',
      'धर्म': 'dharm',
      'राष्ट्रीय': 'rashtriya',
      'विज्ञान': 'vigyan',
    });
  });

  test('uses the spellings people type', () {
    check({
      'में': 'mein',
      'मैं': 'main',
      'नहीं': 'nahi',
      'काम': 'kaam',
      'कम': 'kam',
      'पहला': 'pehla',
      'चाहिए': 'chahiye',
      'अच्छा': 'accha',
      'कुछ': 'kuch',
      'वाला': 'wala',
      'विकास': 'vikas',
      'हूँ': 'hoon',
    });
  });

  test('knows z and f with and without their dots', () {
    check({
      'ज़मीन': 'zamin',
      'जमीन': 'zamin',
      'काफ़ी': 'kafi',
      'काफी': 'kafi',
      'फिर': 'phir',
      'जाना': 'jana',
      // The same letter, stored as one character and as two.
      '\u0921\u093c\u0930': 'dar',
      '\u095c\u0930': 'dar',
    });
  });

  test('never leaves Devanagari behind, whatever the input', () {
    for (var first = 0x900; first < 0x980; first++) {
      for (var second = 0x900; second < 0x980; second++) {
        final text = String.fromCharCodes([first, second, 0x915]);
        expect(hasDevanagari(toRoman(text)), isFalse, reason: text);
      }
    }
  });
}
