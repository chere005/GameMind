#!/usr/bin/env python3
"""Builds data/words.txt: every word GameMind accepts.

Input: Hunspell en_US folder (.dic + .aff). Suffixes expand everywhere, prefixes on bare stems only; keeps a-z, 4-15
letters. "!"-flagged (offensive) words are always dropped, so no slur is typeable.

The words an edition adds back, and the words GameMind leaves out, are not in this repo: --blocklist reads them from a
file (an edition overlay's), with two sections of space-separated stems, each taken with its common forms:
  [swearing]      "!"-flagged words the edition keeps (never slurs)
  [tame_blocked]  further words GameMind leaves out
Every word left out of data/words.txt that the edition accepts is written to --extra-out (the overlay's file).
Without --blocklist nothing is left out but the "!" words.

Also checks the answer lists: core/lists/*.gd against data/words.txt, and any --lists file (an edition's) against
it plus the extra words (WORDLE: five letters; BEE: seven distinct letters).
Usage (repo root): python3 tools/words.py <dictionary folder> [--blocklist FILE --extra-out FILE] [--lists FILE ...]
"""
import argparse
import re
from pathlib import Path


def read_blocklist(path):
    """{"swearing": [...], "tame_blocked": [...]} from the sectioned file."""
    sections, current = {"swearing": [], "tame_blocked": []}, None
    for line in Path(path).read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("[") and line.endswith("]"):
            current = line[1:-1]
            if current not in sections:
                raise ValueError("unknown section %s in %s" % (line, path))
        elif current is None:
            raise ValueError("%s: words before a [section]" % path)
        else:
            sections[current] += line.split()
    return sections


SUFFIXES = ["", "s", "es", "ed", "d", "ing", "er", "ers", "y", "ly", "ies", "ier", "iest", "ness"]


def parse_aff(path):
    rules = {}  # flag -> ("SFX"|"PFX", cross, [(strip, add, condition regex)])
    for line in path.read_text(encoding="utf-8").splitlines():
        parts = line.split()
        if len(parts) >= 4 and parts[0] in ("PFX", "SFX") and parts[3].isdigit():
            rules[parts[1]] = (parts[0], parts[2] == "Y", [])
        elif len(parts) >= 5 and parts[0] in ("PFX", "SFX") and parts[1] in rules:
            strip = "" if parts[2] == "0" else parts[2]
            add = "" if parts[3] == "0" else parts[3].split("/")[0]
            cond = parts[4]
            pattern = re.compile(("^" + cond) if parts[0] == "PFX" else (cond + "$"))
            rules[parts[1]][2].append((strip, add, pattern))
    return rules


def expand(stem, flags, rules):
    out = {stem}
    for flag in flags:
        if flag not in rules:
            continue
        kind, _, entries = rules[flag]
        for strip, add, pattern in entries:
            if not pattern.search(stem):
                continue
            if kind == "SFX" and stem.endswith(strip):
                out.add(stem[: len(stem) - len(strip)] + add)
            elif kind == "PFX" and stem.startswith(strip):
                out.add(add + stem[len(strip):])
    return out


def forms(stem):
    out = set()
    for suffix in SUFFIXES:
        out.add(stem + suffix)
    if stem.endswith("e"):
        out.add(stem[:-1] + "ing")
    if stem.endswith("y"):
        out.add(stem[:-1] + "ies")
        out.add(stem[:-1] + "ied")
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("dictionary", type=Path)
    parser.add_argument("--blocklist", type=Path)
    parser.add_argument("--extra-out", type=Path)
    parser.add_argument("--lists", type=Path, nargs="*", default=[])
    args = parser.parse_args()
    lists = read_blocklist(args.blocklist) if args.blocklist else {"swearing": [], "tame_blocked": []}
    folder = args.dictionary
    rules = parse_aff(next(folder.glob("*.aff")))
    words, offensive = set(), set()
    for line in next(folder.glob("*.dic")).read_text(encoding="utf-8").splitlines()[1:]:
        stem, _, flags = line.partition("/")
        if not re.fullmatch(r"[a-z]+", stem):
            continue
        made = {w for w in expand(stem, flags.replace("!", ""), rules) if re.fullmatch(r"[a-z]{4,15}", w)}
        words |= made
        if "!" in flags:
            offensive |= made
    # "!" words stay (in the edition's extra words only) if swearing, with forms.
    swearing = set()
    for s in lists["swearing"]:
        swearing |= forms(s)
    dropped = offensive - swearing
    words -= dropped
    left_out = set()
    for s in lists["tame_blocked"] + lists["swearing"]:
        left_out |= forms(s)
    left_out |= offensive & swearing
    left_out &= words
    clean = words - left_out
    root = Path(__file__).resolve().parent.parent
    (root / "data").mkdir(exist_ok=True)
    (root / "data" / "words.txt").write_text("\n".join(sorted(clean)) + "\n", encoding="utf-8", newline="\n")
    if args.extra_out:
        args.extra_out.write_text("\n".join(sorted(left_out)) + "\n", encoding="utf-8", newline="\n")
    print("%d words, %d left out (extra words), %d offensive words dropped" % (len(clean), len(left_out), len(dropped)))
    check_lists(sorted((root / "core" / "lists").glob("*.gd")), clean)
    check_lists(args.lists, words)


def check_lists(files, accepted):
    """Reports list entries the dictionary rejects: GameMind's lists are played with data/words.txt, an edition's
    (--lists) with the extra words too. Every constant ending in WORDLE or BEE is a list of that kind."""
    for path in files:
        consts = re.findall(r'const (\w+) := "([^"]*)"', Path(path).read_text(encoding="utf-8"))
        for name in ("WORDLE", "BEE"):
            entries = [w for k, v in consts if k.endswith(name) for w in v.split()]
            bad = []
            for w in entries:
                ok = w in accepted
                if name == "WORDLE":
                    ok = ok and len(w) == 5
                if name == "BEE":
                    ok = ok and len(w) >= 7 and len(set(w)) == 7
                if not ok:
                    bad.append(w)
            dup = len(entries) - len(set(entries))
            print("%s %s: %d entries, %d duplicates, rejected: %s" % (Path(path).name, name, len(entries), dup, " ".join(bad) or "none"))


if __name__ == "__main__":
    main()
