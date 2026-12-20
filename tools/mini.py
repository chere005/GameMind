"""Build the crossword grids from the clue bank: data/mini_tame.txt from data/mini.txt.

An edition's flagged clues ("!" before the clue) live in its overlay: --flagged FILE adds them, and the grids that use
a flagged word go to --flagged-out FILE (that edition's mini_<tone>.txt). Both decks are drawn from one random
sequence, so the committed grids come back only when the flagged clues are given too.
Usage (repo root): python3 tools/mini.py [--flagged FILE --flagged-out FILE]
"""
from collections import defaultdict
from itertools import product
from pathlib import Path
import argparse
import random

parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
parser.add_argument("--flagged", type=Path)
parser.add_argument("--flagged-out", type=Path)
args = parser.parse_args()
root = Path(__file__).resolve().parents[1] / "data"
lines = (root / "mini.txt").read_text(encoding="utf-8").splitlines()
if args.flagged:
    lines += args.flagged.read_text(encoding="utf-8").splitlines()
words = {}
for line in lines:
    word, clue = line.split(" ", 1)
    assert word not in words and len(word) in (3, 5) and clue.strip("!")
    words[word] = clue
flagged = {w for w, clue in words.items() if clue.startswith("!")}
short = [w for w in words if len(w) == 3]
long = [w for w in words if len(w) == 5]


def corners(start):
    # Match the 2x2 overlap of the four short answers.
    pairs = defaultdict(list)
    for x, y in product(short, repeat=2):
        if x != y:
            pairs[x[start:start+2] + y[start:start+2]].append((x, y))
    edge = 2 if start == 0 else 0
    out = defaultdict(list)
    for key, rows in pairs.items():
        columns = pairs.get(key[0]+key[2]+key[1]+key[3], [])
        for (x, y), (u, v) in product(rows, columns):
            if len({x, y, u, v}) == 4:
                out[x[edge]+y[edge], u[edge]+v[edge]].append((x, y, u, v))
    return out


top, bottom = corners(0), corners(1)
rng = random.Random(55)
decks = {"sick": defaultdict(list), "tame": defaultdict(list)}
for x, y in product(long, repeat=2):
    if x == y or x[2] != y[2]:
        continue
    a = top.get((y[:2], x[:2]), [])
    b = bottom.get((y[3:], x[3:]), [])
    if not a or not b:
        continue
    for _ in range(160):
        first, last = rng.choice(a), rng.choice(b)
        if len(set(first+last)) != 8:
            continue
        marked = flagged.intersection(first+last+(x,y))
        grid = first[0]+"##"+first[1]+"##"+x+"##"+last[0]+"##"+last[1]
        pool = decks["sick" if marked else "tame"][x,y]
        if grid not in pool:
            pool.append(grid)

for tone, pools in decks.items():
    if tone != "tame" and not args.flagged:
        continue
    result = []
    while pools and len(result) < 730:
        keys = list(pools)
        rng.shuffle(keys)
        for pair in keys:
            result.append(pools[pair].pop())
            if not pools[pair]:
                del pools[pair]
    result = result[:730]
    assert len(set(result)) == 730
    for grid in result:
        entries = [grid[i:i+5].strip("#") for i in range(0, 25, 5)]
        entries += [grid[i::5].strip("#") for i in range(5)]
        assert len(set(entries)) == 10 and all(w in words for w in entries)
        assert bool(flagged.intersection(entries)) == (tone == "sick")
    print(tone, len(result))
    out = root / f"mini_{tone}.txt" if tone == "tame" else args.flagged_out
    if out:
        out.write_text("\n".join(result)+"\n", encoding="utf-8", newline="\n")
