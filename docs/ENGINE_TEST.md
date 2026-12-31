# Speech engine test

**Result: use large-v3-turbo (q8_0) as the default.** It is the only model tested
that is usable for Hindi and for mixed Hindi-English. The smaller models are only
worth offering for English. Speed on a real phone has not been measured yet, and
that decides whether this default works for phones.

## Accuracy

Percentages are errors, so lower is better.

| Speech | Measure | base (82 MB) | small (264 MB) | large-v3-turbo (874 MB) |
|---|---|---|---|---|
| English, 30 clips | Word error | 9% | 6% | **4%** |
| Hindi, 30 clips | Word error | 106% | 60% | **38%** |
| Hindi, 30 clips | Sound error | 64% | 20% | **12%** |
| Mixed, 30 short clips | Word error | 95% | 77% | **51%** |
| Mixed, 30 short clips | Sound error | 60% | 40% | **23%** |
| Mixed, 5 recordings of about 2 minutes | Word error | 90% | 74% | **49%** |
| Mixed, 5 recordings of about 2 minutes | Sound error | 34% | 40% | **12%** |

Mixed speech was transcribed with the Hindi setting. Word error can pass 100% when
a model writes more words than were spoken.

**How to read this.** *Word error* overstates the problem for Hindi and mixed
speech: a correct word counts as wrong if it is spelled differently or written in
the other script ("filters" instead of फिल्टर्स), and the reference texts are not
consistent about this. *Sound error* compares consonant sounds only, which removes
most of that effect but is approximate. The short mixed clips also have loose
edges, where the audio and reference text do not cover quite the same words; the
longer recordings are the fairer test.

Example of turbo on mixed speech:

> मैसेज़ेज को खोजने के लिए Advanced Filters कैसे निधायत करें? मैसेज फिल्टर्स को
> व्यवस्थित कैसे करें? हम साथ ही सीखेंगे Yahoo अकाउंट को खुद से Configure करना.

The meaning is clear, but निर्धारित is misspelled. Users will need to edit.

## Language setting

- **Auto** chose correctly for all 60 single-language clips with every model, and
  chose Hindi for all 30 mixed clips with small and turbo.
- **For mixed speech, Hindi is the right setting.** With turbo, forcing English
  gave 86% word error and often translated or invented text. Auto already does this.
- Auto listens to the first 30 seconds only, so a recording that changes language
  later keeps the first choice.

## Scripts

With the Hindi setting, turbo wrote only 21% (long recordings) to 38% (short clips)
of the English words in Latin letters and the rest mostly in Devanagari, with no
clear pattern. So the Roman-letter option must convert the Devanagari words
in a text and leave existing Latin words alone. English words will come out
spelled by sound unless they are in the app's word list (`lib/data/text/roman_words.dart`).

## Speed

Measured on a 4-core 2.1 GHz Xeon server, using 9.5 minutes of mixed recordings.
**This does not predict phone speed.**

| Model | Speed | Peak memory |
|---|---|---|
| base | 11 times faster than real time | 221 MB |
| small | 1.8 times faster | 445 MB |
| large-v3-turbo | 2.2 times faster | 1113 MB |

- `small` is no faster than turbo here because it keeps retrying passages it
  cannot make sense of. On English it is several times faster.
- Whisper always processes 30-second blocks, so a 5-second clip takes nearly as
  long as a 30-second one.
- The `q8_0` file of turbo took 6.7 s on a clip where the smaller `q5_0` file
  (574 MB) took 30 s.
- Beam search, a more thorough mode, slowed turbo by about 25% on the long
  recordings without a consistent gain, so it is not used.

## Limits of this test

- The mixed recordings are software tutorials, not everyday conversation, and only
  five long ones were used. Real recordings from intended users would be better.
- Speech was fairly clean. Noise and several speakers were not tested.
- These are public datasets, so the models may have seen some of them in training.

## Data and method

- Hindi and English: [FLEURS](https://huggingface.co/datasets/google/fleurs) test
  sets (CC BY 4.0).
- Mixed: [MUCS 2021](https://www.openslr.org/104/) Hindi-English test set
  (CC BY-SA 4.0), 30 speakers.
- Models: [whisper.cpp files](https://huggingface.co/ggerganov/whisper.cpp), run
  through the same engine code as the app.

To repeat it on Linux:

```sh
python3 tool/engine_test/prepare.py work          # downloads about 2.5 GB
cmake -S tool/engine_test -B work/build -G Ninja && cmake --build work/build
for set in hi en mixed long; do
  languages="$set"
  [ $set = mixed ] && languages="hi en"
  [ $set = long ] && languages="hi"
  ls work/clips/${set}_*.pcm | work/build/bin/engine_test \
    work/models/ggml-large-v3-turbo-q8_0.bin 4 detect $languages
done > work/turbo.tsv
python3 tool/engine_test/score.py work/manifest.jsonl work/turbo.tsv
```
