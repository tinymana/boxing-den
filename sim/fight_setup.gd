class_name FightSetup
extends RefCounted
## Builds a ready-to-run FightSim from data files.

const FIGHTER_DIR := "res://data/fighters/"
const STYLES_PATH := "res://data/styles.json"


static func fighter_ids() -> Array[String]:
	var ids: Array[String] = []
	for file in DirAccess.get_files_at(FIGHTER_DIR):
		if file.ends_with(".json"):
			ids.append(file.get_basename())
	ids.sort()
	return ids


static func load_fighter(id: String) -> FighterProfile:
	if id.begins_with("gen:"):
		return FighterProfile.from_dict(FighterGenerator.make(int(id.substr(4))))
	return FighterProfile.load_file(FIGHTER_DIR + id + ".json")


static func create(id_a: String, id_b: String, fight_seed: int, rounds: int = 3, cfg: SimConfig = null) -> FightSim:
	var config := cfg if cfg != null else SimConfig.load_from()
	var sim := FightSim.new()
	sim.setup(load_fighter(id_a), load_fighter(id_b), SimConfig.load_json(STYLES_PATH), config, fight_seed, rounds)
	return sim
