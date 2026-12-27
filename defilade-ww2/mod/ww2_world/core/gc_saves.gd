extends RefCounted
## The campaign on disk. A save is written aside and then put in place, the one before it stays next to it (.bak):
## a game that dies while saving costs a week, not the campaign. A file nobody can read is never written over: it is put aside (.old).
## `note`: what the player has to be told about his save, "" when all is well; the screen shows it once and clears it.

const Words := preload("gc_staff_words.gd")

static var note := ""

static func write(path: String, text: String) -> bool:
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	if FileAccess.get_file_as_bytes(path + ".tmp").is_empty():
		return false
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(_abs(path), _abs(path + ".bak"))
	return DirAccess.rename_absolute(_abs(path + ".tmp"), _abs(path)) == OK

static func read(path: String, version: int) -> Dictionary:
	## The save, or the one before it when the last is damaged; {} when neither can be played.
	note = ""
	var d := _parse(path)
	if good(d, version):
		return d
	var newer: bool = int(d.get("version", 0)) > version
	var b := _parse(path + ".bak")
	if not newer and good(b, version):
		note = Words.pick("Последнее сохранение повреждено, кампания продолжается с предыдущего. Потеряно не больше одного хода.",
			"The last save is damaged, the campaign goes on from the one before it. No more than one turn is lost.")
		return b
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(_abs(path), _abs(path + ".old"))
	note = (Words.pick("Сохранение сделано в более новой версии мода и здесь не открывается. Обновите мод или начните новую кампанию.", "The save was made with a newer version of the mod and cannot be opened here. Update the mod or start a new campaign.") if newer
		else Words.pick("Прежняя кампания шла на другой карте, здесь её не продолжить. Начата новая.", "The earlier campaign was played on another map and cannot go on here. A new one has begun.") if int(d.get("version", 0)) in range(1, version)
		else Words.pick("Сохранение не открылось, начата новая кампания.", "The save could not be opened, a new campaign has begun.")) \
		+ " " + Words.pick("Старый файл не удалён, он лежит рядом: %s", "The old file is not deleted, it lies next to it: %s") % (path + ".old").get_file()
	return {}

static func good(d: Dictionary, version: int) -> bool:
	return int(d.get("version", 0)) == version and d.get("regions") is Dictionary and d.get("factions") is Dictionary and d.get("armies") is Dictionary \
		and d.get("units") is Dictionary and not d["regions"].is_empty() and d.has("turn") and d.has("month") and d.has("seed") and d.has("rng_state") and d.has("next_army")

static func _parse(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var j := JSON.new()           # quiet: a damaged file is expected here, JSON.parse_string would print an error
	if j.parse(FileAccess.get_file_as_string(path)) != OK or not (j.data is Dictionary):
		return {}
	return j.data

static func _abs(path: String) -> String:
	return ProjectSettings.globalize_path(path)
