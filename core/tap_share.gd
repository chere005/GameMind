## Tap to share: the seed passed between two iPhones held together. The iOS half is export/ios/tap-share.swift, which
## the app cannot call: the two meet in two small files in `folder`. No nodes/ui; only App uses it.
class_name TapShare
extends RefCounted

const OFFER := "tap-offer.txt"  ## the seed another iPhone may take
const RECEIVED := "tap-seed.txt"  ## a seed that arrived

## "" where there is nothing to tap: every platform but iOS, and iPads (tests set a folder of their own).
static var folder: String = "user://" if OS.has_feature("ios") and not OS.get_model_name().begins_with("iPad") else ""

static func available() -> bool:
	return not folder.is_empty()

## Offers `code` to an iPhone held next to this one; "" offers nothing.
static func offer(code: String) -> void:
	if not available():
		return
	var path := folder.path_join(OFFER)
	if code.is_empty():
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
		return
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(code)

## The seed that arrived since the last call, "" if none or if what came is not a seed.
static func take() -> String:
	if not available() or not FileAccess.file_exists(folder.path_join(RECEIVED)):
		return ""
	var path := folder.path_join(RECEIVED)
	var code := SharedSeed.normalize(FileAccess.get_file_as_string(path))
	DirAccess.remove_absolute(path)
	return code
