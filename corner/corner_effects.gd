class_name CornerEffects
extends RefCounted
## What corner work does to a boxer between rounds. Pure game logic: the
## minigames only produce a quality score (0..1) and hand it to these
## functions, so the CPU corner, auto-assist and tests use the exact same
## rules as the player.
##
## These are abstract game mechanics, not medical procedures. Treatment slows
## bleeding and eases the effect of swelling for a while; it never removes the
## underlying damage.

## Rest on the stool. Applied to both boxers automatically at the bell.
static func natural_recovery(f: FighterState, cfg: SimConfig) -> void:
	var rate := cfg.f("stamina", "break_recovery", 0.55) * (0.6 + 0.6 * f.profile.attr("recovery"))
	f.stamina_max = minf(100.0, f.stamina_max + cfg.f("stamina", "break_max_recovery", 2.0))
	f.stamina = minf(f.stamina_max, f.stamina + (f.stamina_max - f.stamina) * rate)
	f.head_damage *= 1.0 - cfg.f("stamina", "break_head_recovery", 0.2)
	f.composure = minf(100.0, f.composure + 3.0)
	f.hurt_ticks = 0
	f.unanswered = 0


## Slows active bleeding on one side. The cut itself stays.
static func treat_cut(f: FighterState, side: int, quality: float, cfg: SimConfig, skill: float = 1.0) -> Dictionary:
	var before := float(f.bleed[side])
	var reduction := clampf(cfg.f("corner", "cut_max_reduction", 0.85) * clampf(quality, 0.0, 1.0) * skill, 0.0, 0.95)
	f.bleed[side] = before * (1.0 - reduction)
	# The same swabs and pressure stem a bloody nose or lip. The damage underneath stays.
	for place: String in f.face_blood:
		f.face_blood[place] = float(f.face_blood[place]) * (1.0 - reduction * 0.9)
	return {"bleed_before": before, "bleed_after": float(f.bleed[side])}


## Temporarily eases how much swelling on one side affects the boxer.
static func treat_swelling(f: FighterState, side: int, quality: float, cfg: SimConfig, skill: float = 1.0) -> Dictionary:
	var relief := clampf(cfg.f("corner", "swelling_max_relief", 0.6) * clampf(quality, 0.0, 1.0) * skill, 0.0, 0.8)
	f.swelling_relief[side] = maxf(float(f.swelling_relief[side]), relief)
	return {"relief": float(f.swelling_relief[side]), "effective": f.effective_swelling(side)}


static func hydrate(f: FighterState, quality: float, cfg: SimConfig, skill: float = 1.0) -> Dictionary:
	var before := f.stamina
	var gain := cfg.f("corner", "hydration_max_stamina", 6.0) * clampf(quality, 0.0, 1.0) * skill
	f.stamina = minf(f.stamina_max, f.stamina + gain)
	return {"stamina_gain": f.stamina - before}


static func breathe(f: FighterState, quality: float, cfg: SimConfig, skill: float = 1.0) -> Dictionary:
	var q := clampf(quality, 0.0, 1.0) * skill
	var stamina_before := f.stamina
	var composure_before := f.composure
	f.composure = minf(100.0, f.composure + cfg.f("corner", "breathing_max_composure", 15.0) * q)
	f.stamina_max = minf(100.0, f.stamina_max + q)
	f.stamina = minf(f.stamina_max, f.stamina + cfg.f("corner", "breathing_max_stamina", 4.0) * q)
	return {"stamina_gain": f.stamina - stamina_before, "composure_gain": f.composure - composure_before}


## approach: "fire_up", "reassure" or "technical". The same words land
## differently depending on the boxer's personality.
static func motivate(f: FighterState, approach: String, cfg: SimConfig, skill: float = 1.0) -> Dictionary:
	var table: Dictionary = cfg.section("motivation").get(f.profile.personality, {})
	var effect: Dictionary = table.get(approach, {})
	var out := {}
	for key: String in ["confidence", "composure", "trust"]:
		var delta := float(effect.get(key, 0.0))
		if delta > 0.0:
			delta *= skill
		out[key] = delta
	f.confidence = clampf(f.confidence + float(out["confidence"]), 0.0, 100.0)
	f.composure = clampf(f.composure + float(out["composure"]), 0.0, 100.0)
	f.trust = clampf(f.trust + float(out["trust"]), 0.0, 100.0)
	return out


## Auto-assist for one action, for players who prefer management to dexterity.
static func auto_quality(cfg: SimConfig) -> float:
	return cfg.f("corner", "auto_assist_quality", 0.6)


## The computer-run corner: competent, never brilliant.
static func cpu_corner(f: FighterState, opp: FighterState, cfg: SimConfig) -> void:
	var q := cfg.f("corner", "cpu_quality", 0.55)
	var cut_side := f.worst_cut_side()
	if float(f.bleed[cut_side]) > 5.0:
		treat_cut(f, cut_side, q, cfg)
	var swell_side := f.worst_swelling_side()
	if float(f.swelling[swell_side]) > 20.0:
		treat_swelling(f, swell_side, q, cfg)
	hydrate(f, q, cfg)
	breathe(f, q, cfg)
	# Simple tactical read: chase the fight when behind, protect a tired boxer.
	var landed_gap := float(f.total_stats["landed"]) - float(opp.total_stats["landed"])
	if landed_gap < -10.0:
		f.tactics.set_value("aggression", 0.5)
		f.tactics.set_value("punch_volume", 0.5)
	if f.stamina < 45.0:
		f.tactics.set_value("conservation", 0.5)
	if opp.body_damage > 40.0:
		f.tactics.set_value("target", -0.5)
