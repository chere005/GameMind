## The puzzles a game has finished (or given up), newest last, capped at CAP. Each game's model keeps its own list in its
## own save under "history"; a save without it loads as an empty list. No nodes/ui; only the models call it.
class_name History
extends RefCounted

const CAP := 100
const SOLVED := "solved"
const GAVE_UP := "gave_up"
const _DAY := 86400  ## a puzzle left open longer than this shows no time

static func now() -> int:
	return int(Time.get_unix_time_from_system())

## `list` without the entries `same` matches: a puzzle that is dealt again (the same seed entered again, a repeated
## grid) is the one being played, and its old entry would show the answer.
static func others(list: Array, same: Callable) -> Array:
	return list.filter(func(e: Dictionary) -> bool: return not same.call(e))

## `entry` becomes the newest; the oldest fall off past CAP.
static func add(list: Array, entry: Dictionary) -> void:
	list.append(entry)
	while list.size() > CAP:
		list.pop_front()

## The dictionaries of `raw` that `ok` accepts (the newest CAP of them); [] for anything that is not a list. The fields
## named in `numbers` (a number or a list of them) come back as ints.
static func clean(raw: Variant, ok: Callable, numbers := []) -> Array:
	var out := []
	if raw is Array:
		for e: Variant in raw:
			if e is Dictionary and ok.call(e):
				e["ended"] = int(e["ended"])  # JSON numbers are floats
				e["started"] = clean_time(e["started"])
				e["origin"] = clean_origin(e["origin"])
				for key: String in numbers:  # JSON numbers are floats
					e[key] = Array(e[key]).map(func(v: Variant) -> int: return int(v)) if e[key] is Array else int(e[key])
				out.append(e)
	return out.slice(maxi(0, out.size() - CAP))

## The fields every entry shares: how it ended, when (unix seconds), when it was dealt (0: unknown) and where it came from.
static func stamp(state: String, started: int, origin: Dictionary) -> Dictionary:
	return {"state": state, "ended": now(), "started": started, "origin": origin.duplicate()}

## Whether `e` has valid shared fields and a `state` among `states`.
static func stamp_ok(e: Dictionary, states: Array) -> bool:
	return e.get("state") in states and is_num(e.get("ended")) and is_num(e.get("started")) and e.get("origin") is Dictionary

static func is_num(v: Variant) -> bool:
	return v is int or v is float

## `v` as {"seed": six digits or "", "n": puzzle number} or {} when it is not one. Numbers read back from JSON are
## floats, so this also turns them into ints.
static func clean_origin(v: Variant) -> Dictionary:
	if not v is Dictionary or not is_num(v.get("n")) or v["n"] < 1 or not v.get("seed") is String:
		return {}
	if v["seed"] != "" and SharedSeed.normalize(v["seed"]) != v["seed"]:
		return {}
	return {"seed": v["seed"], "n": int(v["n"])}

## A saved start time (0 when missing or odd).
static func clean_time(v: Variant) -> int:
	return int(v) if is_num(v) and v > 0 else 0

## Seconds a puzzle took from its deal to its end; -1 when unknown or when it sat open for more than a day.
static func seconds(e: Dictionary) -> int:
	var span := int(e.get("ended", 0)) - int(e.get("started", 0))
	return span if int(e.get("started", 0)) > 0 and span >= 0 and span <= _DAY else -1

## 75 -> "1:15", 3725 -> "1:02:05".
static func clock(secs: int) -> String:
	if secs >= 3600:
		return "%d:%02d:%02d" % [secs / 3600, secs / 60 % 60, secs % 60]
	return "%d:%02d" % [secs / 60, secs % 60]

const _MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

## Local date and time, "19 Dec 2026, 14:05".
static func date_text(unix: int) -> String:
	var d := Time.get_datetime_dict_from_unix_time(unix + int(Time.get_time_zone_from_system()["bias"]) * 60)
	return "%d %s %d, %02d:%02d" % [d["day"], _MONTHS[d["month"] - 1], d["year"], d["hour"], d["minute"]]

## "Seed 123 456 · Puzzle 12" (whatever of it is known).
static func origin_text(e: Dictionary) -> String:
	var o := clean_origin(e.get("origin"))
	var parts := []
	if not o.is_empty():
		if o["seed"] != "":
			parts.append("Seed " + SharedSeed.display(o["seed"]))
		parts.append("Puzzle %d" % o["n"])
	return " · ".join(parts)

## 81 digits, 0 for an empty cell.
static func digits(cells: PackedInt32Array) -> String:
	var out := ""
	for d in cells:
		out += str(d)
	return out

static func is_digits(v: Variant, count: int) -> bool:
	if not v is String or v.length() != count:
		return false
	for c: String in v:
		if c < "0" or c > "9":
			return false
	return true

## `v` is an Array of non-empty words of letters a-z, each `length` long when that is given.
static func is_words(v: Variant, length := 0) -> bool:
	if not v is Array:
		return false
	for w: Variant in v:
		if not w is String or w.is_empty() or (length > 0 and w.length() != length):
			return false
		for c: String in w:
			if c < "a" or c > "z":
				return false
	return true
