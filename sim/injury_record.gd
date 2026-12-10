class_name InjuryRecord
extends RefCounted
## What a boxer's face and body look like, as numbers the renderer can draw, and how that
## changes between fights: bruises fade, cuts close, and the worst of them leave scars
## that stay for the rest of his career.
##
## Severity runs 0..3 everywhere (1 mild, 2 moderate, 3 severe), per place, left and right
## kept apart. Bruise places: eye_L/R, cheek_L/R, nose, lip, ribs_L/R, chest.
## Wound and scar places: brow_L/R, cheek_L/R, nose, lip.

const BRUISE_PLACES := ["eye_L", "eye_R", "cheek_L", "cheek_R", "nose", "lip", "ribs_L", "ribs_R", "chest"]
const WOUND_PLACES := ["brow_L", "brow_R", "cheek_L", "cheek_R", "nose", "lip"]
const DAYS_PER_BRUISE_LEVEL := 9.0      # a severe bruise is gone in about four weeks
const DAYS_PER_WOUND_LEVEL := 14.0


## The look of a boxer right now, from the simulation's state.
## bruise/wound = accumulated damage; blood and swelling = what the corner can still ease.
static func view_of(f: FighterState) -> Dictionary:
	var bruise := {}
	var wound := {}
	var blood := {}
	var swell := {}
	for side in 2:
		var where := "L" if side == 0 else "R"
		var raw_swelling := float(f.swelling[side])
		bruise["eye_" + where] = clampf(maxf(raw_swelling / 30.0, float(f.marks["eye_" + where]) / 22.0), 0.0, 3.0)
		bruise["cheek_" + where] = clampf(float(f.marks["cheek_" + where]) / 22.0, 0.0, 3.0)
		bruise["ribs_" + where] = clampf(float(f.marks["ribs_" + where]) / 28.0, 0.0, 3.0)
		wound["brow_" + where] = clampf(float(f.cut[side]) / 11.0, 0.0, 3.0)
		blood["brow_" + where] = clampf(float(f.bleed[side]) / 70.0, 0.0, 1.0)
		wound["cheek_" + where] = clampf((float(f.marks["cheek_" + where]) - 40.0) / 18.0, 0.0, 3.0)      # scraped raw
		blood["cheek_" + where] = 0.3
		swell["eye_" + where] = clampf(f.effective_swelling(side) / 100.0, 0.0, 1.0)       # eased by ice
		swell["cheek_" + where] = clampf(float(f.marks["cheek_" + where]) / 90.0, 0.0, 1.0)
	bruise["nose"] = clampf(float(f.marks["nose"]) / 26.0, 0.0, 3.0)
	bruise["lip"] = clampf(float(f.marks["lip"]) / 30.0, 0.0, 3.0)
	bruise["chest"] = clampf(float(f.marks["chest"]) / 34.0, 0.0, 3.0)
	for place: String in ["nose", "lip"]:
		wound[place] = clampf((float(f.marks[place]) - 26.0) / 16.0, 0.0, 3.0)
		blood[place] = clampf(float(f.face_blood[place]) / 60.0, 0.0, 1.0)
		swell[place] = clampf(float(f.marks[place]) / 85.0, 0.0, 1.0)
	return {"bruise": bruise, "wound": wound, "blood": blood, "swell": swell}


## What he takes home from a fight: the accumulated damage only (blood has been wiped off).
static func wear_of(f: FighterState) -> Dictionary:
	var view := view_of(f)
	return {"bruise": view["bruise"], "wound": view["wound"]}


## What the renderer draws: tonight's damage on top of what he walked in with (old bruises
## that have not finished healing, closed cuts that are dry). `reduced` = the squeamish
## setting: bruises and swelling only, cuts shown as thin closed lines, no blood.
static func combined(view: Dictionary, arriving: Dictionary, reduced: bool = false) -> Dictionary:
	var out := {"bruise": {}, "wound": {}, "blood": {}, "swell": (view["swell"] as Dictionary).duplicate()}
	for place: String in BRUISE_PLACES:
		out["bruise"][place] = maxf(float(view["bruise"].get(place, 0.0)), float((arriving.get("bruise", {}) as Dictionary).get(place, 0.0)))
	for place: String in WOUND_PLACES:
		var tonight := float(view["wound"].get(place, 0.0))
		var old := float((arriving.get("wound", {}) as Dictionary).get(place, 0.0))
		out["wound"][place] = maxf(tonight, old)
		out["blood"][place] = float(view["blood"].get(place, 0.0)) if tonight >= old else 0.0
		if reduced:
			out["wound"][place] = minf(float(out["wound"][place]), 1.0)
			out["blood"][place] = 0.0
	return out


## The scars a generated veteran already carries: roughly one chance per eight fights.
static func veteran_scars(fights: int, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 977 + 31
	var scars := {}
	for chance in fights / 8:
		if rng.randf() < 0.55:
			var place: String = WOUND_PLACES[rng.randi() % 4] if rng.randf() < 0.75 else WOUND_PLACES[4 + rng.randi() % 2]
			scars[place] = mini(3, int(scars.get(place, 0)) + 1)
	return scars


## Adds a finished fight to a boxer's history. `history` = {"bruise", "wound", "scars", "fights"}.
## Scars: a moderate cut scars about half the time, a severe one always; a place that has
## scarred before gets worse, up to 3. `seed_value` makes it repeatable.
static func after_fight(history: Dictionary, wear: Dictionary, seed_value: int) -> Dictionary:
	var out := _blank(history)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 131 + 7
	for place: String in BRUISE_PLACES:
		out["bruise"][place] = maxf(float(out["bruise"].get(place, 0.0)), float((wear["bruise"] as Dictionary).get(place, 0.0)))
	for place: String in WOUND_PLACES:
		var severity := float((wear["wound"] as Dictionary).get(place, 0.0))
		out["wound"][place] = maxf(float(out["wound"].get(place, 0.0)), severity)
		var roll := rng.randf()
		if severity >= 2.5 or (severity >= 1.5 and roll < 0.5) or (severity >= 0.9 and roll < 0.12):
			out["scars"][place] = mini(3, int(out["scars"].get(place, 0)) + 1)
	out["fights"] = int(out["fights"]) + 1
	return out


## Time passes: bruises and open wounds heal, scars do not.
static func heal(history: Dictionary, days: float) -> Dictionary:
	var out := _blank(history)
	for place: String in out["bruise"]:
		out["bruise"][place] = maxf(0.0, float(out["bruise"][place]) - days / DAYS_PER_BRUISE_LEVEL)
	for place: String in out["wound"]:
		out["wound"][place] = maxf(0.0, float(out["wound"][place]) - days / DAYS_PER_WOUND_LEVEL)
	return out


static func _blank(history: Dictionary) -> Dictionary:
	return {
		"bruise": (history.get("bruise", {}) as Dictionary).duplicate(),
		"wound": (history.get("wound", {}) as Dictionary).duplicate(),
		"scars": (history.get("scars", {}) as Dictionary).duplicate(),
		"fights": int(history.get("fights", 0)),
	}
