#!/usr/bin/env python3
"""Scores engine_test output.  Usage: score.py <manifest.jsonl> <results.tsv>...

WER / CER: word and character error rate; lower is better.
Sound error: like CER, but both texts are first reduced to consonant sounds, so
"format" and "फॉर्मेट" count as equal. Approximate; use it to compare models on
mixed speech, where WER punishes a correct word written in the other script.
"""
import json, re, sys, unicodedata
from collections import defaultdict
from pathlib import Path

DEVANAGARI = dict(zip("कखगघङचछजझञटठडढणतथदधनपफबभमयरलळवशषसह",
                      "kkggnccjjnttddnttddnppbbnyrllvsssh"))
DEVANAGARI |= {"ं": "n", "ँ": "n", "फ़": "p", "ज़": "j", "ड़": "d", "ढ़": "d"}
LATIN = [("tion", "sn"), ("ph", "p"), ("sh", "s"), ("ch", "c"), ("th", "t"), ("gh", "g"),
         ("ck", "k"), ("qu", "kv"), ("x", "ks"), ("ce", "s"), ("ci", "s"), ("cy", "s"),
         ("wr", "r"), ("kn", "n"), ("c", "k"), ("q", "k"), ("f", "p"), ("z", "j"),
         ("w", "v"), ("m", "n")]


def normal(text):
    text = unicodedata.normalize("NFKC", text).lower()
    text = "".join(str(unicodedata.digit(c)) if c.isdigit() else c for c in text)
    text = re.sub("[\u200c\u200d'’]", "", text)
    return " ".join("".join(c if unicodedata.category(c)[0] in "LMN" else " "
                            for c in text).split())


def sound(text):
    out = []
    for word in normal(text).split():
        if re.search("[\u0900-\u097f]", word):
            word = "".join(DEVANAGARI.get(c, c if c.isdigit() else "") for c in word)
        else:
            for a, b in LATIN:
                word = word.replace(a, b if b != "c" else "\0")
            word = re.sub("[aeiou]", "", word.replace("\0", "c"))
        word = word.replace("y", "").replace("h", "")
        out.append(re.sub(r"([a-z])\1+", r"\1", word))
    return "".join(out)


def distance(a, b):
    row = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        last, row[0] = row[0], i
        for j, y in enumerate(b, 1):
            last, row[j] = row[j], min(row[j] + 1, row[j - 1] + 1, last + (x != y))
    return row[-1]


def main():
    clips = {row["file"]: row for row in map(json.loads, open(sys.argv[1], encoding="utf-8"))}
    print("| Model | Speech | Setting | WER | CER | Sound error | Hindi chosen | English words in Latin |")
    print("|---|---|---|---|---|---|---|---|")
    for path in sys.argv[2:]:
        found = defaultdict(list)
        chosen = {}
        for line in open(path, encoding="utf-8", errors="ignore"):  # Whisper can emit broken characters.
            file, asked, used, _, _, text = line.rstrip("\n").split("\t")
            if asked == "detect":
                chosen[file] = used
            else:
                found[clips[file]["set"], asked].append((file, text))
        # Auto gives the same text as forcing the language it chooses.
        for (name, asked), rows in list(found.items()):
            for file, text in rows:
                if chosen.get(file) == asked:
                    found[name, "auto"].append((file, text))
        for (name, asked), rows in sorted(found.items()):
            total = defaultdict(int)
            for file, text in rows:
                for kind, form in (("w", lambda t: normal(t).split()), ("c", normal), ("s", sound)):
                    want, got = form(clips[file]["text"]), form(text)
                    total[kind] += distance(want, got)
                    total[kind + "n"] += len(want)
                want = set(re.findall("[a-z]{3,}", clips[file]["text"].lower()))
                total["latin"] += len(want & set(normal(text).split()))
                total["latin_n"] += len(want)
            files = [file for file, _ in rows if file in chosen]
            hindi = sum(chosen[file] == "hi" for file in files)
            rate = lambda k: f"{100 * total[k] / total[k + 'n']:.0f}%"
            latin = f"{100 * total['latin'] / total['latin_n']:.0f}%" if name in ("mixed", "long") else ""
            print(f"| {Path(path).stem} | {name} | {asked} (n={len(rows)}) | {rate('w')} | {rate('c')} "
                  f"| {rate('s')} | {hindi}/{len(files)} | {latin} |")


if __name__ == "__main__":
    main()
