class_name Tactics
extends RefCounted
## Corner instructions. Each value is -1..+1, where 0 means "fight your natural
## fight". How much of an instruction the boxer actually carries out depends on
## FighterState.compliance().

const KEYS := [
	"aggression", "punch_volume", "target", "distance", "defense",
	"counter", "conservation", "ko_urgency", "ring_position",
]

## Player-facing labels: [title, label at -1, label at +1].
const LABELS := {
	"aggression": ["Aggression", "Patient", "Aggressive"],
	"punch_volume": ["Punch volume", "Pick your shots", "Stay busy"],
	"target": ["Preferred target", "Body", "Head"],
	"distance": ["Fighting distance", "Inside", "Outside"],
	"defense": ["Defensive priority", "Take risks", "Defence first"],
	"counter": ["Counterpunching", "Lead off", "Counter"],
	"conservation": ["Stamina conservation", "Empty the tank", "Save energy"],
	"ko_urgency": ["Knockout urgency", "Box for points", "Go for the finish"],
	"ring_position": ["Ring positioning", "Circle away", "Cut off the ring"],
}

var values: Dictionary = {}


func _init() -> void:
	for key: String in KEYS:
		values[key] = 0.0


func get_value(key: String) -> float:
	return float(values.get(key, 0.0))


func set_value(key: String, value: float) -> void:
	if values.has(key):
		values[key] = clampf(value, -1.0, 1.0)


func copy() -> Tactics:
	var t := Tactics.new()
	t.values = values.duplicate()
	return t


func to_dict() -> Dictionary:
	return values.duplicate()
