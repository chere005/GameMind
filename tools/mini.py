"""Build the crossword grids from the clue bank: data/mini_tame.txt from data/mini.txt.

Every grid is a 5x5 with a few black squares, symmetric under a half turn, whose entries are 3-5 letters (mostly 4
and 5); every letter is in one across and one down entry. A backtracking fill tries the entry with the fewest
fitting words first and prefers the words used least so far, so the grids (1095 unless --count says otherwise)
spread the whole bank. A bank line is `word clue`, with alternative clues separated by " | ".
An edition's flagged clues ("!" before the clue) live in its overlay: --flagged FILE adds them, and grids that use
a flagged word (at least one each) go to --flagged-out FILE (that edition's mini_<tone>.txt). Each deck has its own
random sequence, so the tame grids never depend on the flagged clues.
A word is flagged when its first clue is.
Usage (repo root): python3 tools/mini.py [--count N] [--flagged FILE --flagged-out FILE]
"""
from collections import Counter, defaultdict
from pathlib import Path
import argparse
import random

COUNT = 1095
CAP = 20  # most grids one word may appear in
# Black squares ("#") of each shape, rows top to bottom; mirror images are added below. Weights favour 5-letter runs.
SHAPES = [
    ("#...#" + "." * 15 + "#...#", 3),  # 3 5 5 5 3 both ways
    ("##..." + "#...." + "....." + "....#" + "...##", 1),  # 3 4 5 4 3 both ways
    ("##..." + "." * 15 + "...##", 4),  # two 3s, the rest 4s and 5s
    ("#...." + "#...." + "." * 5 + "....#" + "....#", 4),
]

parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
parser.add_argument("--flagged", type=Path)
parser.add_argument("--flagged-out", type=Path)
parser.add_argument("--count", type=int, default=COUNT)
args = parser.parse_args()
root = Path(__file__).resolve().parents[1] / "data"
def bank(path):
    out = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        word, clue = line.split(" ", 1)
        options = [o.strip().removeprefix("!").strip() for o in clue.split(" | ")]
        assert word not in out and 3 <= len(word) <= 5 and word.isalpha() and word.islower() and all(options), line
        out[word] = clue
    return out


base = bank(root / "mini.txt")
words = dict(base)
if args.flagged:
    words.update(bank(args.flagged))  # an edition's clue replaces the tame one, as the stage appends it last
flagged = {w for w, clue in words.items() if clue.startswith("!")}
assert not any(o.strip().startswith("!") for c in base.values() for o in c.split(" | ")), "flagged clues belong in an edition's overlay"


def slots(mask):
    out = []
    for step, starts in ((1, range(0, 25, 5)), (5, range(5))):
        for s in starts:
            line = [s + j * step for j in range(5)]
            run = []
            for i in line + [None]:
                if i is not None and mask[i] == ".":
                    run.append(i)
                    continue
                if run:
                    out.append(run)
                run = []
    return out


def variants(mask):
    rows = [mask[i:i + 5] for i in range(0, 25, 5)]
    found = set()
    for _ in range(2):
        for _ in range(4):
            rows = ["".join(rows[4 - r][c] for r in range(5)) for c in range(5)]  # quarter turn
            found.add("".join(rows))
        rows = [r[::-1] for r in rows]
    return sorted(found)


shapes = []
for mask, weight in SHAPES:
    for v in variants(mask):
        runs = slots(v)
        assert all(len(r) >= 3 for r in runs) and v == v[::-1], v
        cover = Counter(i for r in runs for i in r)
        assert all(cover[i] == 2 for i in range(25) if v[i] == "."), v
        shapes.append((v, runs, weight))


def fill(runs, pool, index, uses, rng, seed_word=None, budget=2500):
    """One grid over `runs` from `pool`, or None. `seed_word` goes in first (a flagged word for that deck)."""
    letters = {}
    chosen = {}
    order = list(range(len(runs)))
    if seed_word:
        fits = [k for k in order if len(runs[k]) == len(seed_word)]
        if not fits:
            return None
        k = rng.choice(fits)
        chosen[k] = seed_word
        letters.update(zip(runs[k], seed_word))
    nodes = [0]

    def candidates(k):
        run = runs[k]
        sets = [index[len(run), j, letters[i]] for j, i in enumerate(run) if i in letters]
        if not sets:
            return pool[len(run)]
        sets.sort(key=len)
        found = set(sets[0])
        for s in sets[1:]:
            found &= s
        return found

    def go():
        nodes[0] += 1
        if nodes[0] > budget:
            return False
        open_runs = [k for k in order if k not in chosen]
        if not open_runs:
            return True
        best, size = None, None
        for k in open_runs:
            n = len(candidates(k))
            if n == 0:
                return False
            if best is None or n < size:
                best, size = k, n
        used = set(chosen.values())
        options = sorted(w for w in candidates(best) if w not in used and uses[w] < CAP)  # sets have no stable order
        options.sort(key=lambda w: rng.random() * (1 + uses[w]))  # used words drift back, never out of reach
        for w in options[:20]:
            placed = [i for i in runs[best] if i not in letters]
            chosen[best] = w
            for i in placed:
                letters[i] = w[runs[best].index(i)]
            if go():
                return True
            del chosen[best]
            for i in placed:
                del letters[i]
        return False

    if not go():
        return None
    return [chosen[k] for k in range(len(runs))], letters


def build(tone):
    rng = random.Random("gamemind-mini-" + tone)
    allowed = list(base) if tone == "tame" else list(words)
    pool = defaultdict(list)
    index = defaultdict(set)
    for w in allowed:
        pool[len(w)].append(w)
        for j, c in enumerate(w):
            index[len(w), j, c].add(w)
    uses = Counter()
    made, tried, misses = Counter(), Counter(), Counter()  # shapes that fill often are tried more
    seeds = sorted(flagged)
    result, seen = [], set()
    tries = 0
    while len(result) < args.count:
        tries += 1
        assert tries < args.count * 60, f"{tone}: only {len(result)} grids"
        shape = rng.choices(range(len(shapes)), [w * (made[i] + 1) / (tried[i] + 2) for i, (_, _, w) in enumerate(shapes)])[0]
        tried[shape] += 1
        mask, runs, _ = shapes[shape]
        seed_word = None
        if tone != "tame":
            seed_word = min(seeds, key=lambda w: uses[w] + misses[w] / 4 + 2 * rng.random())  # rotate; hard ones back off
        got = fill(runs, pool, index, uses, rng, seed_word)
        if not got:
            misses[seed_word] += 1
            continue
        entries, letters = got
        if any(w + "s" in entries for w in entries):
            continue
        grid = "".join(letters.get(i, "#") for i in range(25))
        if grid in seen:
            continue
        seen.add(grid)
        made[shape] += 1
        uses.update(entries)
        result.append(grid)
        if len(result) % 100 == 0:
            print(tone, len(result), "grids after", tries, "tries", flush=True)
    return result, uses


decks = ["tame"] + (["sick"] if args.flagged else [])
def entries_of(grid):
    return ["".join(grid[i] for i in r) for r in slots("".join("#" if c == "#" else "." for c in grid))]


for tone in decks:
    result, uses = build(tone)
    for grid in result:
        entries = entries_of(grid)
        assert len(entries) == len(set(entries)) and all(w in words for w in entries), grid
        assert all(w in base for w in entries) if tone == "tame" else flagged.intersection(entries), grid
    lengths = Counter(len(w) for g in result for w in entries_of(g))
    print(tone, len(result), "grids;", len(uses), "words used, most", uses.most_common(1)[0], "; entries by length", dict(sorted(lengths.items())))
    out = root / f"mini_{tone}.txt" if tone == "tame" else args.flagged_out
    if out:
        with open(out, "w", encoding="utf-8", newline="\n") as f:
            f.write("\n".join(result) + "\n")
