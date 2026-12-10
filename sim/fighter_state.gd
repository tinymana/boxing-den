class_name FighterState
extends RefCounted
## Everything that changes about a boxer during one fight.

const STAT_KEYS := [
	"thrown", "landed", "jabs_thrown", "jabs_landed", "power_thrown",
	"power_landed", "body_landed", "evaded", "blocked", "knockdowns",
	"damage_dealt", "pressure_ticks", "centre_ticks",
]

var index := 0
var profile: FighterProfile
var cfg: SimConfig
var tactics := Tactics.new()
var style_tendencies: Dictionary = {}
var punch_mix: Dictionary = {}

# Position in the ring, metres, ring centre at (0, 0).
var pos := Vector2.ZERO
var move_dir := Vector2.ZERO
var circle_dir := 1

# Condition.
var stamina := 100.0
var stamina_max := 100.0
var head_damage := 0.0
var body_damage := 0.0
var cut := [0.0, 0.0]              # permanent severity, [left, right]
var bleed := [0.0, 0.0]            # active bleeding, treatable
var swelling := [0.0, 0.0]         # permanent for the fight
var swelling_relief := [0.0, 0.0]  # temporary corner relief, 0..1
## Where the punishment has landed, 0..100 per place. It only goes up during a fight:
## this is the accumulated damage the boxer wears (bruising, abrasion, a marked-up body).
## It does not change how the fight plays out; cuts and eye swelling above still do that.
var marks := {"eye_L": 0.0, "eye_R": 0.0, "cheek_L": 0.0, "cheek_R": 0.0, "nose": 0.0, "lip": 0.0, "ribs_L": 0.0, "ribs_R": 0.0, "chest": 0.0}
## Blood from the nose and mouth, 0..100. Like a cut's bleeding, the corner can stem it.
var face_blood := {"nose": 0.0, "lip": 0.0}
var confidence := 60.0
var composure := 60.0
var trust := 60.0
var hurt_ticks := 0
var unanswered := 0

# Current action: "idle", "punch", "clinch" or "down".
var action := "idle"
var action_ticks := 0
var think_ticks := 0
var guarding := false
var punch_id := ""
var punch_phase := 0               # 1 = winding up, 2 = recovering
var punch_is_counter := false
var combo: Array[String] = []

var knockdowns_round := 0          # times this fighter was put down this round
var knockdowns_total := 0
var round_stats: Dictionary = {}
var total_stats: Dictionary = {}


func setup(fighter_index: int, fighter: FighterProfile, config: SimConfig, styles: Dictionary) -> void:
	index = fighter_index
	profile = fighter
	cfg = config
	var style: Dictionary = styles.get(fighter.style, {})
	style_tendencies = style.get("tendencies", {})
	punch_mix = style.get("punch_mix", {})
	confidence = fighter.attr("confidence") * 100.0
	composure = fighter.attr("composure") * 100.0
	trust = 40.0 + 30.0 * fighter.attr("coachability")
	circle_dir = 1 if fighter_index == 0 else -1
	for key: String in STAT_KEYS:
		round_stats[key] = 0.0
		total_stats[key] = 0.0


func reset_round_stats() -> void:
	for key: String in STAT_KEYS:
		round_stats[key] = 0.0
	knockdowns_round = 0


func add_stat(key: String, amount: float = 1.0) -> void:
	round_stats[key] += amount
	total_stats[key] += amount


func stam_frac() -> float:
	return clampf(stamina / 100.0, 0.0, 1.0)


func is_hurt() -> bool:
	return hurt_ticks > 0


func spend_stamina(amount: float) -> void:
	stamina = maxf(0.0, stamina - amount)
	stamina_max = maxf(35.0, stamina_max - amount * cfg.f("stamina", "max_decay_per_cost"))


## Centre-to-centre distance at which a full-extension straight punch lands.
func arm_range() -> float:
	return cfg.f("movement", "arm_range_per_reach", 0.42) * profile.reach_cm / 100.0 + cfg.f("movement", "arm_range_base", 0.42)


func punch_range(id: String) -> float:
	return arm_range() * float(cfg.punch(id).get("range", 1.0))


func in_punch_range(id: String, distance: float) -> bool:
	return distance <= punch_range(id) + 0.08


## How much of the corner's instructions this boxer carries out right now, 0..1.
func compliance() -> float:
	var c := cfg.f("compliance", "base")
	c += cfg.f("compliance", "discipline") * profile.attr("discipline")
	c += cfg.f("compliance", "ring_intelligence") * profile.attr("ring_intelligence")
	c += cfg.f("compliance", "coachability") * profile.attr("coachability")
	c += cfg.f("compliance", "trust") * clampf(trust / 100.0, 0.0, 1.0)
	c -= cfg.f("compliance", "fatigue") * (1.0 - stam_frac())
	if is_hurt():
		c -= cfg.f("compliance", "hurt")
	return clampf(c, cfg.f("compliance", "min", 0.1), 1.0)


## Effective tendency for a tactics key: natural style plus the part of the
## corner instruction the boxer actually follows.
func tendency(key: String) -> float:
	var natural := float(style_tendencies.get(key, 0.0))
	return clampf(natural + tactics.get_value(key) * compliance(), -1.0, 1.0)


func preferred_distance() -> float:
	var t := (tendency("distance") + 1.0) * 0.5
	return lerpf(cfg.f("movement", "inside_distance", 0.6), arm_range() * 0.98, t)


var fire := 0                     # ticks left of letting his hands go (an exchange, a big finish to the round)
var foot_set := false            # feet planted (see BoxingAI._movement)
var foot_ticks := 0

func move_speed() -> float:
	var speed := cfg.f("movement", "base_speed", 1.25)
	speed *= 0.6 + 0.6 * profile.attr("footwork")
	speed *= 0.6 + 0.4 * stam_frac()
	speed *= 1.0 - 0.3 * clampf(body_damage / 100.0, 0.0, 1.0)
	if is_hurt():
		speed *= 0.6
	if action == "punch":
		speed *= cfg.f("movement", "punching_speed_factor", 0.3)
	return speed


## Records where a landed punch struck. `side` is the side of the receiver it landed on
## (0 = his left). Uses no random numbers, so it cannot alter a fight.
func mark_hit(is_body: bool, arc: String, side: int, damage: float) -> void:
	var where := "L" if side == 0 else "R"
	var shares := {}
	if is_body:
		shares = {"ribs_" + where: 0.85, "chest": 0.15} if arc == "hook" else {"chest": 0.7, "ribs_" + where: 0.3}
	elif arc == "hook":
		shares = {"cheek_" + where: 0.6, "eye_" + where: 0.4}
	elif arc == "uppercut":
		shares = {"lip": 0.55, "nose": 0.3, "cheek_" + where: 0.15}
	else:
		shares = {"nose": 0.4, "eye_" + where: 0.3, "lip": 0.2, "cheek_" + where: 0.1}
	for place: String in shares:
		marks[place] = minf(100.0, float(marks[place]) + damage * float(shares[place]) * cfg.f("damage", "mark_scale", 1.0))
	for place: String in face_blood:
		# Once the nose or mouth has taken enough, every further shot there draws blood.
		if shares.has(place) and float(marks[place]) > cfg.f("damage", "face_blood_from", 30.0):
			face_blood[place] = minf(100.0, float(face_blood[place]) + damage * float(shares[place]) * 3.0)


func effective_swelling(side: int) -> float:
	return float(swelling[side]) * (1.0 - float(swelling_relief[side]))


## 0..1, how badly swelling and blood are affecting this boxer's sight.
func vision_penalty() -> float:
	var worst := 0.0
	for side in 2:
		worst = maxf(worst, effective_swelling(side) * 0.6 + float(bleed[side]) * 0.4)
	return clampf(worst / 100.0, 0.0, 1.0)


func offense_rating() -> float:
	var r := 0.5 * profile.attr("accuracy") + 0.3 * profile.attr("hand_speed") + 0.2 * profile.attr("ring_intelligence")
	r *= 0.7 + 0.3 * stam_frac()
	r *= 0.94 + 0.12 * clampf(confidence / 100.0, 0.0, 1.0)
	r -= cfg.f("accuracy", "vision_offense_penalty") * vision_penalty()
	return r


func defense_rating() -> float:
	var r := 0.4 * profile.attr("defense") + 0.35 * profile.attr("reflexes") + 0.25 * profile.attr("footwork")
	r *= 0.7 + 0.3 * stam_frac()
	r += cfg.f("accuracy", "defense_tendency_bonus") * tendency("defense")
	r -= cfg.f("accuracy", "vision_defense_penalty") * vision_penalty()
	if is_hurt():
		r -= cfg.f("accuracy", "hurt_defense_penalty") * (1.2 - 0.4 * clampf(composure / 100.0, 0.0, 1.0))
	if on_ropes():
		r -= cfg.f("movement", "ropes_defense_penalty")
	return r


func on_ropes() -> bool:
	var half := cfg.f("fight", "ring_half_size", 2.9)
	return maxf(absf(pos.x), absf(pos.y)) > half - cfg.f("movement", "ropes_zone", 0.6)


## Which side of the opponent's head/body a punch from this hand lands on.
## 0 = their left, 1 = their right.
func hit_side(hand: String) -> int:
	var is_left_hand := (hand == "lead") == (profile.stance == "orthodox")
	return 1 if is_left_hand else 0


func worst_cut_side() -> int:
	return 0 if float(cut[0]) + float(bleed[0]) >= float(cut[1]) + float(bleed[1]) else 1


func worst_swelling_side() -> int:
	return 0 if float(swelling[0]) >= float(swelling[1]) else 1


## Snapshot for UI and tests.
func condition() -> Dictionary:
	return {
		"stamina": stamina, "stamina_max": stamina_max,
		"head_damage": head_damage, "body_damage": body_damage,
		"cut": cut.duplicate(), "bleed": bleed.duplicate(),
		"swelling": swelling.duplicate(), "swelling_relief": swelling_relief.duplicate(),
		"confidence": confidence, "composure": composure, "trust": trust,
		"hurt": is_hurt(), "compliance": compliance(),
	}
