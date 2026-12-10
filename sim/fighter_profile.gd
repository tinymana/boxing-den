class_name FighterProfile
extends RefCounted
## A boxer's persistent identity and attributes. Loaded from data, never hardcoded.

const ATTRIBUTES := [
	"punch_power", "hand_speed", "accuracy", "combination",
	"footwork", "balance", "reflexes", "defense",
	"chin", "body_durability", "stamina", "recovery",
	"ring_intelligence", "discipline", "aggression", "composure",
	"confidence", "heart", "coachability", "adaptability",
]

var id := ""
var first_name := ""
var last_name := ""
var nickname := ""
var nationality := ""
var age := 25
var height_cm := 178.0
var weight_kg := 70.0
var reach_cm := 180.0
var stance := "orthodox"
var style := "out_boxer"
var personality := "calm"
var record: Dictionary = {}
var appearance: Dictionary = {}
var attributes: Dictionary = {}


static func from_dict(source: Dictionary) -> FighterProfile:
	var p := FighterProfile.new()
	p.id = str(source.get("id", ""))
	p.first_name = str(source.get("first_name", ""))
	p.last_name = str(source.get("last_name", ""))
	p.nickname = str(source.get("nickname", ""))
	p.nationality = str(source.get("nationality", ""))
	p.age = int(source.get("age", 25))
	p.height_cm = float(source.get("height_cm", 178.0))
	p.weight_kg = float(source.get("weight_kg", 70.0))
	p.reach_cm = float(source.get("reach_cm", 180.0))
	p.stance = str(source.get("stance", "orthodox"))
	p.style = str(source.get("style", "out_boxer"))
	p.personality = str(source.get("personality", "calm"))
	p.record = source.get("record", {})
	p.appearance = source.get("appearance", {})
	var attrs: Dictionary = source.get("attributes", {})
	for key: String in ATTRIBUTES:
		p.attributes[key] = clampf(float(attrs.get(key, 50.0)), 1.0, 100.0)
	return p


static func load_file(path: String) -> FighterProfile:
	return from_dict(SimConfig.load_json(path))


func to_dict() -> Dictionary:
	return {
		"id": id, "first_name": first_name, "last_name": last_name,
		"nickname": nickname, "nationality": nationality, "age": age,
		"height_cm": height_cm, "weight_kg": weight_kg, "reach_cm": reach_cm,
		"stance": stance, "style": style, "personality": personality,
		"record": record, "appearance": appearance, "attributes": attributes,
	}


## Attribute normalised to 0..1.
func attr(key: String) -> float:
	return clampf(float(attributes.get(key, 50.0)) / 100.0, 0.0, 1.0)


func display_name() -> String:
	return "%s %s" % [first_name, last_name]


func full_name() -> String:
	if nickname.is_empty():
		return display_name()
	return "%s \"%s\" %s" % [first_name, nickname, last_name]
