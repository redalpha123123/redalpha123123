extends RefCounted
## The second language of the texts in the data files (events, stories, cards, captions, names of movements).
## The files hold Russian; data/world2026/lang/en/<name of the file>.json holds {"the Russian text exactly as in the file": "the English one"}.
## State and saves keep the Russian text, it is translated when it is shown: the language switches with the interface.
## A text without a translation is shown as it is; tests/test_lang.gd does not let one through.

const Tx := preload("gc_text.gd")

static var folder := ""           # .../lang, set by gc_campaign.localise()
static var _read_from := ""
static var _files := {}           # file name -> {Russian: English}
static var _all := {}             # every file together, the first one wins

static func _open() -> void:
	if _read_from == folder:
		return
	_read_from = folder
	_files = {}
	_all = {}
	var dir := folder.path_join("en")
	if folder == "" or not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):          # sorted by name
		if f.ends_with(".json"):
			var d = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(f)))
			if d is Dictionary:
				_files[f.get_basename()] = d
				_all.merge(d)

static func english(ru: String, file := "") -> String:
	## `file`: whose words these are, for short phrases that several files have.
	_open()
	return str(_files.get(file, {}).get(ru, _all.get(ru, ru)))

static func everything() -> Dictionary:
	## {the Russian text: the English one} of every file together.
	_open()
	return _all

static func of(text, file := "") -> String:
	## A text of the data in the language of the interface.
	return english(str(text), file) if Tx.lang == "en" else str(text)

static func all(x, file := ""):
	## The same for everything inside a card, an event, an option. Returns a copy when it translates.
	if Tx.lang != "en":
		return x
	if x is String:
		return english(x, file)
	if x is Array:
		return x.map(func(y): return all(y, file))
	if x is Dictionary:
		var out := {}
		for k in x:
			out[k] = all(x[k], file)
		return out
	return x

static func person(p) -> String:
	## A general, a leader, an official in the language of the interface ("" when the data has no name).
	if not (p is Dictionary):
		return ""
	var ru := str(p.get("name_ru", ""))
	var en := str(p.get("name", ""))
	return ru if Tx.lang == "ru" and ru not in ["", "<null>"] else ("" if en == "<null>" else en)

const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

static func month(m: int) -> String:
	return Tx.t(MONTHS[clampi(m, 1, 12) - 1])

static func date(d: Dictionary) -> String:
	## {month, year}: "March 2027".
	return "%s %d" % [month(int(d["month"])), int(d["year"])]

static func names(faction: Dictionary, ru: String, en := "") -> void:
	## A movement gets its names in both languages (older saves knew only the Russian one).
	faction["name_ru"] = ru
	faction["name_en"] = en if en != "" else english(ru, "movements")
	faction["name"] = faction["name_ru"] if Tx.lang == "ru" else faction["name_en"]
