#!/usr/bin/env python3
"""Downloads the test speech and models, and picks the test clips.

Usage: prepare.py <work folder>     (needs curl, tar and ffmpeg; about 2.5 GB)

Sets: hi and en from FLEURS (CC BY 4.0), mixed from MUCS 2021 Hindi-English
(CC BY-SA 4.0, one clip from each of 30 speakers), 30 clips each; and long, about
two minutes from each of 5 MUCS recordings.
"""
import csv, json, random, re, subprocess, sys
from pathlib import Path

FLEURS = "https://huggingface.co/datasets/google/fleurs/resolve/main/data"
MUCS = "https://openslr.trmal.net/resources/104/Hindi-English_test.tar.gz"
MODELS = "https://huggingface.co/ggerganov/whisper.cpp/resolve/main"
CLIPS = 30


def download(url, target):
    if target.exists():
        return
    target.parent.mkdir(parents=True, exist_ok=True)
    part = target.with_name(target.name + ".part")
    subprocess.run(["curl", "-fL", "--retry", "5", "-C", "-", "-o", part, url], check=True)
    part.rename(target)


def unpack(archive, folder):
    if not folder.exists():
        folder.mkdir()
        subprocess.run(["tar", "xzf", archive, "-C", folder], check=True)


def convert(source, target, *trim):
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", *trim, "-i", source,
                    "-ar", "16000", "-ac", "1", "-f", "s16le", target], check=True)


def main():
    work = Path(sys.argv[1])
    raw, clips = work / "raw", work / "clips"
    clips.mkdir(parents=True, exist_ok=True)
    for model in ("base-q8_0", "small-q8_0", "large-v3-turbo-q8_0"):
        download(f"{MODELS}/ggml-{model}.bin", work / "models" / f"ggml-{model}.bin")

    pick = random.Random(1)
    manifest = []
    for name, folder in (("hi", "hi_in"), ("en", "en_us")):
        download(f"{FLEURS}/{folder}/test.tsv", raw / f"{name}.tsv")
        download(f"{FLEURS}/{folder}/audio/test.tar.gz", raw / f"{name}.tgz")
        unpack(raw / f"{name}.tgz", raw / name)
        with open(raw / f"{name}.tsv", encoding="utf-8") as file:
            rows = list(csv.reader(file, delimiter="\t", quoting=csv.QUOTE_NONE))
        sentences = {row[0]: row for row in rows}  # One recording of each sentence.
        for row in pick.sample(sorted(sentences.values()), CLIPS):
            target = clips / f"{name}_{row[1]}.pcm"
            convert(raw / name / "test" / row[1], target)
            manifest.append({"set": name, "file": str(target), "text": row[2]})

    download(MUCS, raw / "mucs.tgz")
    unpack(raw / "mucs.tgz", raw / "mucs")
    folder = raw / "mucs" / "test"
    texts = dict(line.rstrip("\n").split(" ", 1)
                 for line in open(folder / "transcripts" / "text", encoding="utf-8"))
    speakers, recordings = {}, {}
    for line in open(folder / "transcripts" / "segments", encoding="utf-8"):
        clip, recording, start, end = line.split()
        length = float(end) - float(start)
        recordings.setdefault((clip.split("_")[0], recording), []).append(
            (float(start), float(end), clip))
        # Keep clips that clearly mix languages and fit one 30-second window.
        if 6 <= length <= 28 and len(re.findall(r"[a-z]{3,}", texts[clip])) >= 2:
            speakers.setdefault(clip.split("_")[0], []).append((clip, recording, start, length))
    for speaker in sorted(speakers)[:CLIPS]:
        clip, recording, start, length = pick.choice(speakers[speaker])
        target = clips / f"mixed_{clip}.pcm"
        convert(folder / f"{recording}.wav", target, "-ss", start, "-t", str(length))
        manifest.append({"set": "mixed", "file": str(target), "text": texts[clip]})

    for key in random.Random(1).sample(sorted(recordings), 5):
        parts = sorted(recordings[key])
        begin = parts[3][0]  # Skips the spoken title.
        parts = [part for part in parts if part[0] >= begin and part[1] <= begin + 120]
        target = clips / f"long_{key[1]}.pcm"
        convert(folder / f"{key[1]}.wav", target, "-ss", str(begin), "-t",
                str(parts[-1][1] - begin))
        manifest.append({"set": "long", "file": str(target),
                         "text": " ".join(texts[part[2]] for part in parts)})

    with open(work / "manifest.jsonl", "w", encoding="utf-8") as file:
        for row in manifest:
            file.write(json.dumps(row, ensure_ascii=False) + "\n")
    print({name: sum(row["set"] == name for row in manifest) for name in ("hi", "en", "mixed", "long")})


main()
