import 'roman_words.dart';

/// Which letters Hindi is shown in.
enum HindiScript { devanagari, roman }

final _devanagari = RegExp('[\u0900-\u097f]');
final _word = RegExp('[\u0900-\u0963\u0970-\u097f\u200c\u200d]+');

bool hasDevanagari(String text) => text.contains(_devanagari);

/// Writes the Devanagari in [text] with Roman letters, the way people type
/// Hindi in messages: नमस्ते becomes namaste. Everything else stays unchanged.
String toRoman(String text) {
  if (!hasDevanagari(text)) return text;
  return text
      .replaceAllMapped(_word, (match) => _romanWord(match[0]!))
      .replaceAll(RegExp('[।॥]'), '.')
      .replaceAllMapped(
        RegExp('[०-९]'),
        (match) => '${match[0]!.codeUnitAt(0) - 0x966}',
      );
}

Map<String, String> _parse(String words) => {
  for (final entry in words.trim().split(RegExp(r'\s+')))
    entry.substring(0, entry.indexOf('=')): entry.substring(
      entry.indexOf('=') + 1,
    ),
};

final _hindi = _parse(hindiWords);
final _english = _parse(englishWords);

const _nukta = '\u093c';
const _virama = '\u094d';

/// One spelling for letters that Unicode can write in several ways.
String _normalise(String word) => word
    .replaceAllMapped(
      RegExp('[\u0958-\u095f]'),
      (match) => '${'कखगजडढफय'[match[0]!.codeUnitAt(0) - 0x958]}$_nukta',
    )
    .replaceAll('ँ', 'ं')
    .replaceAll(RegExp('[\u200c\u200dऽ]'), '');

/// Puts back the dots that speech recognition leaves out.
String _restoreDots(String word) {
  if (word.contains(_nukta)) return word;
  var result = word;
  if (zWords.any(word.startsWith)) result = result.replaceAll('ज', 'ज$_nukta');
  if (!phWords.any(word.startsWith)) {
    result = result.replaceAll('फ', 'फ$_nukta');
  }
  return result;
}

String _romanWord(String original) {
  final word = _normalise(original);
  final plain = word.replaceAll(_nukta, '');
  final known = _hindi[word] ?? _hindi[plain] ?? _english[plain];
  if (known != null) return known;
  // "फाइलों को" is said and typed as "files ko".
  if (plain.endsWith('ों') || plain.endsWith('ें')) {
    final singular = _english[plain.substring(0, plain.length - 2)];
    if (singular != null) {
      return singular.endsWith('s') ? singular : '${singular}s';
    }
  }
  return _bySound(_restoreDots(word));
}

const _consonants = {
  'क': 'k', 'ख': 'kh', 'ग': 'g', 'घ': 'gh', 'ङ': 'n', //
  'च': 'ch', 'छ': 'chh', 'ज': 'j', 'झ': 'jh', 'ञ': 'n',
  'ट': 't', 'ठ': 'th', 'ड': 'd', 'ढ': 'dh', 'ण': 'n',
  'त': 't', 'थ': 'th', 'द': 'd', 'ध': 'dh', 'न': 'n', 'ऩ': 'n',
  'प': 'p', 'फ': 'ph', 'ब': 'b', 'भ': 'bh', 'म': 'm',
  'य': 'y', 'र': 'r', 'ऱ': 'r', 'ल': 'l', 'ळ': 'l', 'व': 'v',
  'श': 'sh', 'ष': 'sh', 'स': 's', 'ह': 'h',
};
const _withNukta = {
  'क': 'q', 'ख': 'kh', 'ग': 'gh', 'ज': 'z', 'ड': 'd', 'ढ': 'dh', 'फ': 'f', //
};
const _signs = {
  'ा': 'aa', 'ि': 'i', 'ी': 'ii', 'ु': 'u', 'ू': 'uu', 'ृ': 'ri', //
  'े': 'e', 'ै': 'ai', 'ो': 'o', 'ौ': 'au', 'ॉ': 'o', 'ॅ': 'e', 'ॆ': 'e',
  'ॊ': 'o',
};
const _vowels = {
  'अ': 'a', 'आ': 'aa', 'इ': 'i', 'ई': 'ii', 'उ': 'u', 'ऊ': 'uu', //
  'ऋ': 'ri', 'ए': 'e', 'ऐ': 'ai', 'ओ': 'o', 'औ': 'au', 'ऑ': 'o', 'ऍ': 'e',
};

/// A written unit: consonants followed by a vowel, or a vowel alone.
class _Syllable {
  _Syllable(this.consonants, this.vowel, {required this.written});

  final List<String> consonants;

  /// Empty if it is silent.
  String vowel;

  /// Whether the vowel has its own sign. An unwritten "a" can be silent.
  final bool written;
  bool nasal = false;
}

List<_Syllable> _syllables(String word) {
  final result = <_Syllable>[];
  var pending = <String>[];
  for (var i = 0; i < word.length; i++) {
    final letter = word[i];
    if (_consonants[letter] case var sound?) {
      if (i + 1 < word.length && word[i + 1] == _nukta) {
        sound = _withNukta[letter] ?? sound;
        i++;
      }
      pending.add(sound);
      final next = i + 1 < word.length ? word[i + 1] : '';
      if (next == _virama) {
        i++;
        if (i + 1 < word.length) continue;
        result.add(_Syllable(pending, '', written: true));
      } else if (_signs[next] case final vowel?) {
        result.add(_Syllable(pending, vowel, written: true));
        i++;
      } else {
        result.add(_Syllable(pending, 'a', written: false));
      }
      pending = [];
    } else if (_vowels[letter] case final vowel?) {
      result.add(_Syllable([...pending], vowel, written: true));
      pending = [];
    } else if (letter == 'ं' && result.isNotEmpty) {
      result.last.nasal = true;
    } else if (letter == 'ः' && result.isNotEmpty && i == word.length - 1) {
      result.add(_Syllable(['h'], '', written: true));
    }
  }
  return result;
}

/// Hindi does not say every unwritten "a": करना is karna, not karana.
void _silence(List<_Syllable> syllables) {
  final last = syllables.last;
  if (syllables.length > 1 && !last.written && !last.nasal) {
    final sounds = last.consonants;
    final before = sounds.length > 1 ? sounds[sounds.length - 2] : '';
    // The "a" is heard where the word could not be said without it: mitra.
    final needed = switch (sounds.last) {
      'y' => before != '' || syllables[syllables.length - 2].vowel[0] == 'i',
      'r' || 'l' || 'v' => before != '' && before != 'r',
      'n' => before == 'j',
      _ => false,
    };
    if (!needed) last.vowel = '';
  }
  for (var i = syllables.length - 2; i > 0; i--) {
    final current = syllables[i];
    final next = syllables[i + 1];
    if (!current.written &&
        !current.nasal &&
        current.consonants.length == 1 &&
        syllables[i - 1].vowel.isNotEmpty &&
        next.vowel.isNotEmpty &&
        next.consonants.length == 1) {
      current.vowel = '';
    }
  }
}

String _bySound(String word) {
  final syllables = _syllables(word);
  if (syllables.isEmpty) return '';
  _silence(syllables);
  final single = syllables.where((s) => s.vowel.isNotEmpty).length == 1;
  final result = StringBuffer();

  for (final (i, syllable) in syllables.indexed) {
    final isLast = i == syllables.length - 1;
    final next = isLast ? null : syllables[i + 1];
    var vowel = syllable.vowel;

    result.write(_cluster(syllable.consonants, vowel));
    // पहला is said and typed "pehla".
    if (vowel == 'a' &&
        !syllable.written &&
        next != null &&
        next.vowel.isEmpty &&
        next.consonants.length == 1 &&
        next.consonants.single == 'h' &&
        i + 1 < syllables.length - 1) {
      vowel = 'e';
    }
    final open = isLast && !syllable.nasal;
    vowel = switch (vowel) {
      // काम (kaam) must not look like कम (kam).
      'aa' when single && !open => 'aa',
      'aa' when i == 0 && syllable.consonants.isEmpty => 'aa',
      'aa' => 'a',
      'ii' when i == 0 && !open => 'ee',
      'ii' => 'i',
      'uu' when i == 0 && !open => 'oo',
      'uu' => 'u',
      // गए, चाहिए: a "y" is heard between the vowels.
      'e'
          when i > 0 &&
              syllable.consonants.isEmpty &&
              !syllables[i - 1].vowel.startsWith('u') =>
        'ye',
      _ => vowel,
    };
    if (syllable.nasal && isLast && syllable.vowel == 'e') vowel += 'i';
    result.write(vowel);
    if (syllable.nasal) {
      final following = next?.consonants.firstOrNull ?? '';
      result.write(following.startsWith(RegExp('[pbmv]')) ? 'm' : 'n');
    }
  }
  return result.toString();
}

String _cluster(List<String> sounds, String vowel) {
  final joined = sounds.join(' ');
  final spelled = switch (joined) {
    'j n' => 'gy',
    'k sh' => 'ksh',
    'ch ch' || 'ch chh' => 'cch',
    // कुछ, पिछली: the breath is only heard before a vowel.
    'chh' when vowel.isEmpty => 'ch',
    _ => sounds.join(),
  };
  // व sounds like "w" in वाला and स्वागत, but like "v" in विकास and पर्व.
  if (sounds.lastOrNull == 'v' &&
      (vowel == 'aa' ||
          sounds.length > 1 &&
              !const {'r', 'm', 'n'}.contains(sounds[sounds.length - 2]))) {
    return '${spelled.substring(0, spelled.length - 1)}w';
  }
  return spelled;
}
