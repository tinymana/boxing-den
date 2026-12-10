class_name SimConfig
extends RefCounted
## Balance values for the fight simulation, loaded from data/balance.json.
## Every tuning number the simulation uses is read through this class so the
## game can be rebalanced without touching code.

const DEFAULT_PATH := "res://data/balance.json"

var data: Dictionary = {}


static func load_from(path: String = DEFAULT_PATH) -> SimConfig:
	var config := SimConfig.new()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) == TYPE_DICTIONARY:
		config.data = parsed
	else:
		push_error("SimConfig: could not parse %s" % path)
	return config


static func load_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) == TYPE_DICTIONARY:
		return parsed
	push_error("SimConfig: could not parse %s" % path)
	return {}


## Float value from a section, e.g. f("damage", "cut_chance").
func f(section: String, key: String, fallback: float = 0.0) -> float:
	var block: Variant = data.get(section)
	if typeof(block) == TYPE_DICTIONARY and block.has(key):
		return float(block[key])
	return fallback


func i(section: String, key: String, fallback: int = 0) -> int:
	return int(round(f(section, key, float(fallback))))


func flag(section: String, key: String, fallback: bool = false) -> bool:
	var block: Variant = data.get(section)
	if typeof(block) == TYPE_DICTIONARY and block.has(key):
		return bool(block[key])
	return fallback


func section(name: String) -> Dictionary:
	var block: Variant = data.get(name)
	if typeof(block) == TYPE_DICTIONARY:
		return block
	return {}


func punch(id: String) -> Dictionary:
	return section("punches").get(id, {})


func punch_ids() -> Array:
	return section("punches").keys()


func judges() -> Array:
	var list: Variant = data.get("judges")
	if typeof(list) == TYPE_ARRAY:
		return list
	return []
