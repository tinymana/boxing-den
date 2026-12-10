class_name FighterDialogue
extends RefCounted
## What the boxer says on the stool. Every line is gated on the real
## simulation state, so the boxer never claims something that is not true.
## Line text lives in data/dialogue.json; the "voice_event" id on each line is
## what a future voice system (e.g. generated speech) would key on.

const DATA_PATH := "res://data/dialogue.json"


## Ids of every line whose condition currently holds for this boxer.
static func active_ids(me: FighterState, opp: FighterState) -> Array[String]:
	var ids: Array[String] = []
	if me.effective_swelling(0) >= 55.0:
		ids.append("eye_left")
	if me.effective_swelling(1) >= 55.0:
		ids.append("eye_right")
	if maxf(float(me.bleed[0]), float(me.bleed[1])) >= 35.0:
		ids.append("cut_bad")
	if me.stamina < 35.0:
		ids.append("gassed")
	if me.body_damage >= 40.0:
		ids.append("body_hurt")
	if me.knockdowns_round > 0:
		ids.append("was_down")
	if opp.stamina < 45.0 and me.stamina > opp.stamina + 10.0:
		ids.append("opp_tired")
	if opp.head_damage >= 45.0 or opp.knockdowns_round > 0:
		ids.append("opp_hurt")
	var landed_gap := float(me.round_stats["landed"]) - float(opp.round_stats["landed"])
	if absf(landed_gap) <= 4.0:
		ids.append("unsure")
	if landed_gap >= 8.0 and me.confidence >= 60.0:
		ids.append("confident")
	if me.head_damage >= 35.0 and me.composure < 55.0:
		ids.append("rattled")
	if ids.is_empty():
		ids.append("fine")
	return ids


## The lines to show, most urgent first.
static func lines(me: FighterState, opp: FighterState, max_lines: int = 2) -> Array[Dictionary]:
	var active := active_ids(me, opp)
	var data := SimConfig.load_json(DATA_PATH)
	var out: Array[Dictionary] = []
	for entry: Dictionary in data.get("lines", []):
		if active.has(str(entry.get("id", ""))):
			out.append(entry)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["priority"]) > float(b["priority"]))
	if out.size() > max_lines:
		out.resize(max_lines)
	return out
