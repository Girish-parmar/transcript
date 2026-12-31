# Sample audio

Short clips for trying the app and for the engine tests. They are
in different formats so that trying them also tries each decoder.

| File | Spoken text | Source | Licence |
|---|---|---|---|
| `english.m4a` | In some areas boiling water for a minute is enough, in others several minutes are needed. | [FLEURS](https://huggingface.co/datasets/google/fleurs), en_us test set, Google | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| `hindi.mp3` | लड़ाई के आख़िरी दो सालों में, पहले के साथी अब दुश्मन बन गए थे और शीत युद्ध की शुरुआत हो चुकी थी. | FLEURS, hi_in test set | CC BY 4.0 |
| `mixed.wav` | इस tutorial में हमने custom animation effect options के बारे में सीखा | [MUCS 2021](https://www.openslr.org/104/), Hindi-English test set | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) |

Changes made: `english.m4a` and `hindi.mp3` were converted from WAV; `mixed.wav` was
cut from a longer recording. The WAV versions of the first two are in
`packages/whisper_engine/test/data/` and are used by the engine tests.
`packages/audio_decoder/test/data/stereo.m4a` is the Hindi clip in another format.
