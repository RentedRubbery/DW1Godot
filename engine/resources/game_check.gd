class_name TinselGameCheck
extends RefCounted

## Looks over the game folder before the game starts: is everything there, is it the right size, and is it the version this engine
## was checked against? Nothing is stored here but the fingerprints of the known version(s) (file sizes and SHA-256 of the small files).
##
## What "version" can mean (ScummVM's tinsel engine, which this one follows, tells these apart):
##  - language: ENGLISH.IDX / .SMP / .TXT are really <LANGUAGE>.IDX / .SMP / .TXT (the engine falls back to ENGLISH when a language is missing);
##  - platform: the PC files (little-endian) vs Macintosh and Saturn (big-endian) and PlayStation (a different archive format);
##  - release: floppy, CD and later patched builds, which differ in their data (scene scripts, handle numbers, sample numbers).
## The engine core (INDEX, scenes, the p-code VM) is generic. The fixes and additions are not: they name film handles, sample ids and
## string ids found in THIS release's data. So a release not in KNOWN still runs, but with the fixes and additions switched off.

## Known releases. `files`: name -> [size, sha256] (sha "" = size only, for the huge sound file).
const KNOWN := [
	{
		"id": "dw1_pc_english_may1995",
		"name": "Discworld (PC, English, INDEX of 7 May 1995)",
		"index_sha": "668e9908663a478e0ec16384b35bbf52fc6280da012ffaa96d773121099bfbab",
		"files": {
			"ENGLISH.IDX": [27400, "583ee1a397778c34a704a85e39487229ec765cd5151305ac2e775464d3b073ee"],
			"ENGLISH.TXT": [228878, "dcc7e72178fb9aa70a92f8d32508c2132283912aadd4ed15befedbe3ebfb227d"],
			"MIDI.DAT": [882402, "769edf8702869777e20819a63745fc910bb05f2b198e2a756871c8c9d5cb7916"],
			"ENGLISH.SMP": [344717974, ""],
		},
	},
]

## INDEX entries that are allowed to be absent from the folder: SCENEMEN.SCN is the scene hopper's menu scene (a developer tool). The
## folder has DISCMAP.GRA instead, from which the engine builds it in memory, and a release will not ship the hopper at all.
const OPTIONAL_FILES := ["scenemen.scn"]

## What to do with a complete folder that is not in KNOWN (for instance the earlier .GRA build). true: run the fixes and additions anyway and
## see how much of them still lines up (they name handles and ids of the verified release, so some may misfire). false: switch them all off.
const RUN_FIXES_ON_UNKNOWN := true

## The earlier build (Discworld CD v1: NAME.GRA scene files, recognised from the names in its INDEX) can be read by the engine, but the fixes, additions and a few scenes were made
## for the CD v2 files (NAME.SCN) and misbehave on it, so it is turned away with a message. Set true to let it through again.
const SUPPORT_GRA := false
const GRA_TEXT := "Discworld 1 CD v1 Files Found.\n\nThis project was created using the Discworld CD v2 files, which use .scn filetypes over the v1's .gra files.\n\nThis project does not currently support Discworld CD v1 files.\n\nPlease supply the Discworld CD v2 files in the data folder."

const REQUIRED_EXTRA := ["MIDI.DAT"] ## without these the game starts but is silent / incomplete (a warning, not a stop)
const MAX_LISTED := 6

class Report extends RefCounted:
	var fatal := PackedStringArray() ## the game cannot run
	var warnings := PackedStringArray() ## it can, with something missing
	var language := ""
	var version_id := "" ## "" = not a known release
	var version_name := ""
	var index_sha := ""
	var fingerprint := {} ## name -> [size, sha] of what is on disk (for adding a release to KNOWN)
	var gra := false ## the CD v1 build: its INDEX lists NAME.GRA scene files where CD v2 has NAME.SCN

	## A release that is recognised but turned away (its message replaces the usual ones).
	func unsupported() -> bool:
		return gra and not TinselGameCheck.SUPPORT_GRA

	func ok() -> bool:
		return fatal.is_empty()

	## True only for a release the fixes and additions were written against.
	func verified() -> bool:
		return fatal.is_empty() and version_id != ""

	func text() -> String:
		var out := PackedStringArray()
		if unsupported():
			return TinselGameCheck.GRA_TEXT
		if not fatal.is_empty():
			out.append("The Discworld game files are not complete:")
			out.append_array(fatal)
		elif version_id == "":
			out.append("Unrecognised version of the game files (INDEX fingerprint %s)." % index_sha.left(16))
			if TinselGameCheck.RUN_FIXES_ON_UNKNOWN:
				out.append("It runs with the fixes and additions on, but they were made for: " + String(TinselGameCheck.KNOWN[0]["name"]) + ", so some may be wrong here.")
			else:
				out.append("It runs, but the fixes and additions are switched off, because they were made for: " + String(TinselGameCheck.KNOWN[0]["name"]) + ".")
		else:
			out.append("Game files OK: " + version_name + (" (" + language + ")" if language != "" else ""))
		out.append_array(warnings)
		return "\n".join(out)

static func _sha(path: String) -> String:
	return FileAccess.get_sha256(path)

static func _size(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_length() if f != null else -1

## Check an initialised resource manager's folder.
static func inspect(rm: TinselResourceManager) -> Report:
	var r := Report.new()
	var dir := rm.data_dir
	if dir == null or rm.handles == null:
		r.fatal.append("No game folder was opened.")
		return r
	# every file the INDEX names must be there, at the size the INDEX records (the same test the loader applies one file at a time)
	var missing: Array = []
	var wrong: Array = []
	var checked := 0
	for e in rm.handles.entries:
		if e.name == "" or OPTIONAL_FILES.has(e.name.to_lower()):
			continue
		var p := dir.resolve(e.file_name if e.file_name != "" else e.name)
		checked += 1
		if p == "":
			missing.append(e.name)
		else:
			var sz := _size(p)
			if sz != e.size:
				wrong.append("%s (%d bytes, expected %d)" % [e.name, sz, e.size])
	if checked > 0 and (missing.size() + wrong.size()) * 2 > checked:
		r.fatal.append("Most of the files do not match the INDEX: this does not look like the PC version of the game (the Macintosh, Saturn and PlayStation files are laid out differently and are not supported).")
	elif not missing.is_empty():
		r.fatal.append("%d file(s) missing: %s" % [missing.size(), _listed(missing)])
	if not wrong.is_empty() and r.fatal.is_empty():
		r.fatal.append("%d file(s) are the wrong size (damaged or from another version): %s" % [wrong.size(), _listed(wrong)])
	# language files: ENGLISH.* or another language's
	for base in ["ENGLISH", "FRENCH", "GERMAN", "ITALIAN", "SPANISH", "HEBREW", "RUSSIAN", "JAPANESE"]:
		if dir.has_file(base + ".IDX"):
			r.language = base.capitalize()
			break
	if r.language == "":
		r.fatal.append("No <LANGUAGE>.IDX file (ENGLISH.IDX for the English game) was found.")
	else:
		for ext in [".SMP", ".TXT"]:
			if not dir.has_file(r.language.to_upper() + ext):
				r.fatal.append("%s%s is missing (the speech and text of the game)." % [r.language.to_upper(), ext])
	for f in REQUIRED_EXTRA:
		if not dir.has_file(f):
			r.warnings.append(f + " is missing: there will be no music.")
	# fingerprint
	r.gra = rm.handles.gra_named
	r.index_sha = _sha(dir.resolve("INDEX"))
	for fname in ["ENGLISH.IDX", "ENGLISH.TXT", "ENGLISH.SMP", "MIDI.DAT"]:
		var p := dir.resolve(fname)
		if p != "":
			r.fingerprint[fname] = [_size(p), "" if fname == "ENGLISH.SMP" else _sha(p)]
	if r.fatal.is_empty():
		for k in KNOWN:
			if _matches(k, r):
				r.version_id = k["id"]
				r.version_name = k["name"]
				break
	return r

static func _matches(k: Dictionary, r: Report) -> bool:
	if String(k["index_sha"]) != r.index_sha:
		return false
	var files: Dictionary = k["files"]
	for f in files:
		if not r.fingerprint.has(f):
			return false
		var want: Array = files[f]
		var have: Array = r.fingerprint[f]
		if int(want[0]) != int(have[0]) or (String(want[1]) != "" and String(want[1]) != String(have[1])):
			return false
	return true

static func _listed(a: Array) -> String:
	var shown := a.slice(0, MAX_LISTED)
	return ", ".join(shown) + (" ... and %d more" % (a.size() - MAX_LISTED) if a.size() > MAX_LISTED else "")
