class_name BoxerHistory
extends RefCounted
## Keeps each boxer's injury history on disk (user://boxer_history.json), so the marks of
## past fights carry over: bruises heal with time, scars stay. Until the career mode sets
## real dates, each new fight is taken to be DAYS_BETWEEN_FIGHTS after the last.

const PATH := "user://boxer_history.json"
const DAYS_BETWEEN_FIGHTS := 56.0

static func _all() -> Dictionary:
	if not FileAccess.file_exists(PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return parsed if parsed is Dictionary else {}


## The boxer's history as he arrives for a new fight (healed for the time since the last).
static func arriving(id: String) -> Dictionary:
	return InjuryRecord.heal(_all().get(id, {}), DAYS_BETWEEN_FIGHTS)


static func record(id: String, wear: Dictionary, seed_value: int) -> void:
	var everything := _all()
	everything[id] = InjuryRecord.after_fight(InjuryRecord.heal(everything.get(id, {}), DAYS_BETWEEN_FIGHTS), wear, seed_value)
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(everything, "\t"))
