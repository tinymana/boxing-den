class_name FightSim
extends RefCounted
## Deterministic boxing simulation. Knows nothing about rendering, cameras,
## audio or UI: it advances in fixed ticks and reports what happened as plain
## event dictionaries. The 3D presentation, the headless batch runner and the
## (future) background league simulation all drive this same class.
##
## Same seed + same corner inputs = same fight, punch for punch.

enum Phase { PRE_FIGHT, ROUND, COUNT, BREAK, FINISHED }

const TICKS_PER_SECOND := 10
const TICK_SECONDS := 0.1

var cfg: SimConfig
var rng := RandomNumberGenerator.new()
var seed_value := 0
var fighters: Array[FighterState] = []
var judges: Array[Judge] = []

var phase: Phase = Phase.PRE_FIGHT
var total_rounds := 3
var round_number := 0
var round_ticks := 0
var round_length_ticks := 1800
var tick_count := 0
var result: Dictionary = {}

## Events since the last take_events() call.
var events: Array[Dictionary] = []
## Rolling hash of every event emitted; used to prove determinism.
var checksum := 0
## Set false for batch runs so events are hashed but not stored.
var keep_events := true

var _ring_half := 2.9
var _down_index := -1
var _count_ticks := 0
var _getup_count := 0
var _clinch_ticks := 0


func setup(profile_a: FighterProfile, profile_b: FighterProfile, styles: Dictionary, config: SimConfig, fight_seed: int, rounds: int = 3) -> void:
	cfg = config
	seed_value = fight_seed
	rng.seed = fight_seed
	total_rounds = rounds
	round_length_ticks = cfg.i("fight", "round_seconds", 180) * TICKS_PER_SECOND
	_ring_half = cfg.f("fight", "ring_half_size", 2.9)
	fighters.clear()
	for n in 2:
		var state := FighterState.new()
		state.setup(n, profile_a if n == 0 else profile_b, cfg, styles)
		fighters.append(state)
	judges.clear()
	var judge_index := 0
	for source: Dictionary in cfg.judges():
		var judge := Judge.new()
		judge.setup(source, fight_seed * 31 + 1009 * (judge_index + 1))
		judges.append(judge)
		judge_index += 1


func start_fight() -> void:
	if phase != Phase.PRE_FIGHT:
		return
	_begin_round()


## Advances the fight by one tick (0.1 s of fight time).
func step() -> void:
	match phase:
		Phase.ROUND:
			tick_count += 1
			_step_round()
		Phase.COUNT:
			tick_count += 1
			_step_count()


func take_events() -> Array[Dictionary]:
	var out := events
	events = []
	return out


func is_finished() -> bool:
	return phase == Phase.FINISHED


func round_seconds_left() -> float:
	return maxf(0.0, float(round_length_ticks - round_ticks) * TICK_SECONDS)


func official_judges() -> Array[Judge]:
	var out: Array[Judge] = []
	for judge in judges:
		if judge.official:
			out.append(judge)
	return out


func unofficial_judge() -> Judge:
	for judge in judges:
		if not judge.official:
			return judge
	return null


# --- Corner / between-rounds API -------------------------------------------

## Ends the break. The ringside doctor looks at both boxers first, so corner
## work on cuts and swelling can be what keeps the fight alive.
func start_next_round() -> void:
	if phase != Phase.BREAK:
		return
	for fighter in fighters:
		if _doctor_stops(fighter):
			_finish(1 - fighter.index, "TKO", "doctor")
			return
	_begin_round()


func throw_towel(fighter_index: int) -> void:
	if phase == Phase.FINISHED or phase == Phase.PRE_FIGHT:
		return
	_finish(1 - fighter_index, "TKO", "corner")


## Runs the whole fight with CPU corners on both sides. Used by the headless
## runner, tests and (later) background league fights.
func run_to_end(max_ticks: int = 400000) -> Dictionary:
	if phase == Phase.PRE_FIGHT:
		start_fight()
	var guard := 0
	while phase != Phase.FINISHED and guard < max_ticks:
		if phase == Phase.BREAK:
			for fighter in fighters:
				CornerEffects.cpu_corner(fighter, fighters[1 - fighter.index], cfg)
			start_next_round()
		else:
			step()
		guard += 1
	return result


# --- Round flow -------------------------------------------------------------

func _begin_round() -> void:
	round_number += 1
	round_ticks = 0
	_clinch_ticks = 0
	var offset := cfg.f("fight", "start_offset", 1.3)
	for fighter in fighters:
		fighter.reset_round_stats()
		fighter.pos = Vector2(-offset if fighter.index == 0 else offset, 0.0)
		fighter.move_dir = Vector2.ZERO
		_go_idle(fighter, 6 + fighter.index)
		fighter.hurt_ticks = 0
		fighter.unanswered = 0
	phase = Phase.ROUND
	_emit({"type": "round_start"})


func _step_round() -> void:
	round_ticks += 1
	for fighter in fighters:
		_passive(fighter)
		fighter.fire = maxi(0, fighter.fire - 1)
	# The ten-second warning: both men try to steal the round with a big finish.
	if round_length_ticks - round_ticks == int(10.0 / TICK_SECONDS):
		for fighter in fighters:
			if not fighter.is_hurt() and fighter.stam_frac() > 0.25:
				fighter.fire = int(10.0 / TICK_SECONDS)
		_emit({"type": "exchange", "reason": "ten_seconds"})

	if _clinch_ticks > 0:
		_step_clinch()
	else:
		# Alternate who acts first so neither corner gets a standing edge.
		var first := tick_count % 2
		for k in 2:
			if phase != Phase.ROUND:
				break
			var fighter := fighters[(first + k) % 2]
			_step_fighter(fighter, fighters[1 - fighter.index])
		if phase == Phase.ROUND:
			_move_fighters()

	if phase == Phase.ROUND:
		_check_referee()
	if phase == Phase.ROUND and round_ticks >= round_length_ticks:
		_end_round()


func _passive(f: FighterState) -> void:
	var regen := cfg.f("stamina", "regen_per_tick") * (0.6 + 0.8 * f.profile.attr("recovery"))
	if f.action == "clinch":
		regen *= cfg.f("stamina", "clinch_regen_factor", 1.6)
	elif f.action == "punch":
		regen *= 0.3
	elif f.guarding:
		regen *= cfg.f("stamina", "guard_regen_factor", 0.8)
	regen *= 1.0 + 0.3 * maxf(0.0, f.tendency("conservation"))
	f.stamina = minf(f.stamina_max, f.stamina + regen)

	for side in 2:
		if float(f.cut[side]) > 0.0:
			f.bleed[side] = minf(100.0, float(f.bleed[side]) + float(f.cut[side]) * cfg.f("damage", "bleed_per_tick"))
		if float(f.swelling_relief[side]) > 0.0:
			f.swelling_relief[side] = maxf(0.0, float(f.swelling_relief[side]) - cfg.f("corner", "swelling_relief_decay_per_tick"))

	if f.hurt_ticks > 0:
		f.hurt_ticks -= 1
		if f.hurt_ticks == 0:
			f.unanswered = 0


func _step_fighter(f: FighterState, o: FighterState) -> void:
	if f.action == "punch":
		f.action_ticks -= 1
		if f.action_ticks > 0:
			return
		if f.punch_phase == 1:
			_resolve_punch(f, o)
			if phase == Phase.ROUND and f.action == "punch":
				f.punch_phase = 2
				f.action_ticks = _recover_ticks(f)
			return
		# Recovery finished: next punch of the combination, or reset.
		f.punch_phase = 0
		if not f.combo.is_empty() and o.action != "down":
			var next_punch: String = f.combo.pop_front()
			if f.in_punch_range(next_punch, f.pos.distance_to(o.pos)):
				_start_punch(f, next_punch, false)
				return
		# After letting his hands go a boxer resets before the next attack;
		# busy fighters reset faster.
		var reset := float(rng.randi_range(cfg.i("ai", "reset_min", 4), cfg.i("ai", "reset_max", 9)))
		reset *= 1.0 - 0.35 * f.tendency("punch_volume")
		_go_idle(f, maxi(1, int(round(reset))))
		return

	f.think_ticks -= 1
	if f.think_ticks > 0:
		return
	var decision := BoxingAI.decide(f, o, rng, cfg)
	f.move_dir = decision["move"]
	f.guarding = decision["guard"]
	f.think_ticks = rng.randi_range(cfg.i("ai", "think_min", 2), cfg.i("ai", "think_max", 4)) + int(round((1.0 - f.profile.attr("reflexes")) * 2.0))
	match str(decision["action"]):
		"punch":
			f.combo.clear()
			for id: String in decision["punches"]:
				f.combo.append(id)
			var first_punch: String = f.combo.pop_front()
			_start_punch(f, first_punch, false)
		"clinch":
			_try_clinch(f, o)


func _go_idle(f: FighterState, think: int) -> void:
	f.action = "idle"
	f.action_ticks = 0
	f.punch_phase = 0
	f.punch_id = ""
	f.punch_is_counter = false
	f.combo.clear()
	f.think_ticks = think


func _start_punch(f: FighterState, id: String, is_counter: bool) -> void:
	var punch := cfg.punch(id)
	f.action = "punch"
	f.punch_id = id
	f.punch_phase = 1
	f.punch_is_counter = is_counter
	f.guarding = false
	var windup := int(punch["windup"])
	if is_counter:
		windup = maxi(1, windup - 1)
	f.action_ticks = windup
	f.spend_stamina(float(punch["stamina"]) * (1.25 - 0.5 * f.profile.attr("stamina")))
	_emit({"type": "punch_start", "attacker": f.index, "punch": id, "counter": is_counter, "windup": windup})


func _recover_ticks(f: FighterState) -> int:
	var base := float(cfg.punch(f.punch_id)["recover"])
	var ticks := base * (1.3 - 0.5 * f.profile.attr("hand_speed")) * (1.3 - 0.3 * f.stam_frac())
	if not f.combo.is_empty():
		ticks *= 0.6
	return maxi(1, int(round(ticks)))


func _move_fighters() -> void:
	for f in fighters:
		if f.action == "down" or f.move_dir == Vector2.ZERO:
			continue
		f.pos += f.move_dir * f.move_speed() * TICK_SECONDS
		var limit := _ring_half - 0.3
		f.pos = Vector2(clampf(f.pos.x, -limit, limit), clampf(f.pos.y, -limit, limit))

	var a := fighters[0]
	var b := fighters[1]
	var gap := b.pos - a.pos
	var min_sep := cfg.f("fight", "min_separation", 0.45)
	if gap.length() < min_sep:
		var dir := gap.normalized() if gap.length() > 0.001 else Vector2.RIGHT
		var push := (min_sep - gap.length()) * 0.5
		a.pos -= dir * push
		b.pos += dir * push
		var limit := _ring_half - 0.3
		a.pos = Vector2(clampf(a.pos.x, -limit, limit), clampf(a.pos.y, -limit, limit))
		b.pos = Vector2(clampf(b.pos.x, -limit, limit), clampf(b.pos.y, -limit, limit))

	# Ring generalship and pressure, for the judges.
	for f in fighters:
		var o := fighters[1 - f.index]
		if f.pos.length() < o.pos.length():
			f.add_stat("centre_ticks")
		# Pressure: walking the other man down, or standing in his chest at close range by choice.
		if f.move_dir.dot((o.pos - f.pos).normalized()) > 0.3:
			f.add_stat("pressure_ticks")
		elif f.preferred_distance() < f.arm_range() * 0.95 and f.pos.distance_to(o.pos) <= f.preferred_distance() + 0.1:
			f.add_stat("pressure_ticks", 0.05)


# --- Punch resolution -------------------------------------------------------

func _resolve_punch(a: FighterState, d: FighterState) -> void:
	var punch := cfg.punch(a.punch_id)
	var is_body: bool = punch["target"] == "body"
	var is_power: bool = punch["power"]
	var arc := str(punch["arc"])
	var side := a.hit_side(str(punch["hand"]))
	var distance := a.pos.distance_to(d.pos)
	var ev := {
		"type": "punch_result", "attacker": a.index, "defender": d.index,
		"punch": a.punch_id, "counter": a.punch_is_counter, "target": str(punch["target"]),
		"side": side, "result": "missed", "damage": 0.0, "hurt": false, "cut": false,
	}
	a.add_stat("thrown")
	a.add_stat("power_thrown" if is_power else "jabs_thrown")

	# Out of range: hits nothing but air.
	if not a.in_punch_range(a.punch_id, distance):
		a.spend_stamina(float(punch["stamina"]) * (cfg.f("stamina", "miss_cost_factor", 1.25) - 1.0))
		d.add_stat("evaded")
		_emit(ev)
		return

	var p_land := cfg.f("accuracy", "base_land") + float(punch["acc"])
	p_land += (a.offense_rating() - d.defense_rating()) * cfg.f("accuracy", "rating_spread")
	# Crowded: a boxer forced to fight closer than he wants to defends worse.
	p_land += clampf((d.preferred_distance() - distance) * cfg.f("accuracy", "crowded_penalty"), 0.0, cfg.f("accuracy", "crowded_max"))
	if a.punch_is_counter:
		p_land += cfg.f("accuracy", "counter_bonus")
	if d.action == "punch":
		# Punching leaves you open, most of all while pulling the hand back.
		p_land += cfg.f("accuracy", "open_during_windup") if d.punch_phase == 1 else cfg.f("accuracy", "open_during_recovery")
	elif d.guarding:
		p_land -= cfg.f("accuracy", "guard_bonus") * (0.5 if is_body else 1.0)
	p_land = clampf(p_land, cfg.f("accuracy", "min_land"), cfg.f("accuracy", "max_land"))

	if rng.randf() >= p_land:
		_defended(a, d, punch, arc, ev)
		return

	# Clean connection.
	var quality := rng.randf_range(cfg.f("damage", "quality_min", 0.4), 1.0)
	var damage := float(punch["damage"]) * (0.55 + 0.9 * a.profile.attr("punch_power")) * quality
	damage *= 0.7 + 0.3 * a.stam_frac()
	damage *= 0.92 + 0.16 * clampf(a.confidence / 100.0, 0.0, 1.0)
	if a.punch_is_counter:
		damage *= cfg.f("damage", "counter_multiplier", 1.25)

	ev["result"] = "landed"
	ev["damage"] = damage
	# A clean power shot starts something. The man who landed it follows up; the man who
	# took it either bites down and fires back or covers up, depending on who he is.
	if is_power and damage >= cfg.f("ai", "exchange_from", 7.0):
		var was_trading := a.fire > 0 and d.fire > 0
		a.fire = maxi(a.fire, cfg.i("ai", "exchange_ticks", 25))
		var pride := 0.25 + 0.3 * maxf(d.tendency("aggression"), 0.0) + (0.2 if d.profile.personality == "fiery" else 0.0)
		if d.stam_frac() > 0.3 and rng.randf() < pride:
			d.fire = maxi(d.fire, cfg.i("ai", "exchange_ticks", 25) - 5)
		if a.fire > 0 and d.fire > 0 and not was_trading:
			_emit({"type": "exchange", "reason": "trade"})
	a.add_stat("landed")
	a.add_stat("power_landed" if is_power else "jabs_landed")
	a.add_stat("damage_dealt", damage)
	a.unanswered = 0
	a.confidence = minf(100.0, a.confidence + (0.5 if is_power else 0.15))
	for judge in judges:
		judge.notice_punch(a.index, is_power, damage)

	var impact := 0.0
	if is_body:
		a.add_stat("body_landed")
		d.body_damage = minf(100.0, d.body_damage + damage * cfg.f("damage", "body_damage_scale") * (1.4 - 0.8 * d.profile.attr("body_durability")))
		d.stamina = maxf(0.0, d.stamina - damage * cfg.f("damage", "body_stamina_drain"))
		d.stamina_max = maxf(35.0, d.stamina_max - damage * cfg.f("damage", "body_stamina_max_drain"))
		d.mark_hit(true, str(punch.get("arc", "straight")), side, damage)
		if is_power and d.body_damage >= cfg.f("knockdown", "body_kd_damage") and rng.randf() < cfg.f("knockdown", "body_kd_chance") * quality:
			impact = 99.0  # A body shot that folds him.
	else:
		var chin := d.profile.attr("chin") * (0.75 + 0.25 * d.stam_frac())
		impact = damage * (1.0 + d.head_damage / 100.0) * (1.5 - chin)
		d.head_damage = minf(100.0, d.head_damage + damage * cfg.f("damage", "head_damage_scale") * (1.3 - 0.6 * d.profile.attr("chin")))
		d.swelling[side] = minf(100.0, float(d.swelling[side]) + damage * cfg.f("damage", "swelling_scale"))
		ev["cut"] = _maybe_cut(d, side, quality, is_power)
		d.mark_hit(false, str(punch.get("arc", "straight")), side, damage)

	if d.is_hurt():
		d.unanswered += 1
	d.confidence = maxf(0.0, d.confidence - (0.4 if is_power else 0.1))

	var went_down := false
	if impact >= 99.0:
		went_down = true
	elif not is_body:
		if impact > cfg.f("knockdown", "kd_threshold"):
			var p_down := clampf((impact - cfg.f("knockdown", "kd_threshold")) / cfg.f("knockdown", "kd_scale", 12.0), 0.0, cfg.f("knockdown", "kd_max_chance", 0.8))
			if d.is_hurt():
				p_down = minf(0.95, p_down * cfg.f("knockdown", "kd_hurt_multiplier", 1.5))
			went_down = rng.randf() < p_down
		if not went_down and impact > cfg.f("knockdown", "hurt_threshold"):
			var span := lerpf(cfg.f("knockdown", "hurt_ticks_max", 35.0), cfg.f("knockdown", "hurt_ticks_min", 15.0), d.profile.attr("recovery"))
			span *= 1.0 + (impact - cfg.f("knockdown", "hurt_threshold")) / 10.0
			d.hurt_ticks = maxi(d.hurt_ticks, int(round(span)))
			d.composure = maxf(0.0, d.composure - 5.0)
			d.combo.clear()
			ev["hurt"] = true

	_emit(ev)
	if went_down:
		_knockdown(d, a, impact)


func _defended(a: FighterState, d: FighterState, punch: Dictionary, arc: String, ev: Dictionary) -> void:
	a.spend_stamina(float(punch["stamina"]) * (cfg.f("stamina", "miss_cost_factor", 1.25) - 1.0))
	var evasive := (0.4 + 0.8 * d.profile.attr("reflexes")) * (0.5 + 0.5 * d.stam_frac())
	if d.is_hurt() or d.action == "punch":
		evasive *= 0.4
	var block_w := 1.0 + (1.0 if d.guarding else 0.0)
	var options := {"blocked": block_w}
	match arc:
		"straight":
			options["slipped"] = evasive
			options["parried"] = evasive * 0.8
		"hook":
			options["ducked"] = evasive
			options["weaved"] = evasive * 0.7
		_:
			options["slipped"] = evasive * 0.8
	var total := 0.0
	for key: String in options:
		total += float(options[key])
	var roll := rng.randf() * total
	var outcome := "blocked"
	for key: String in options:
		outcome = key
		roll -= float(options[key])
		if roll <= 0.0:
			break

	ev["result"] = outcome
	if outcome == "blocked":
		# Arms and gloves take it: it costs wind but scores nothing.
		var chip := float(punch["damage"]) * (0.55 + 0.9 * a.profile.attr("punch_power")) * cfg.f("damage", "block_chip", 0.2)
		d.stamina = maxf(0.0, d.stamina - chip * 0.5)
		ev["damage"] = chip
		d.add_stat("blocked")
	else:
		d.add_stat("evaded")
	_emit(ev)

	# Make him miss, make him pay.
	if d.action == "punch" or d.is_hurt():
		return
	var p_counter := cfg.f("ai", "counter_base") + cfg.f("ai", "counter_tendency") * (d.tendency("counter") + 1.0) * 0.5
	p_counter *= (0.5 + 0.5 * d.profile.attr("reflexes")) * (0.4 + 0.6 * d.stam_frac())
	if outcome == "blocked":
		p_counter *= 0.5
	if rng.randf() < p_counter:
		var counter_id := BoxingAI.pick_counter(d, a.pos.distance_to(d.pos), rng, cfg)
		if counter_id != "":
			d.combo.clear()
			_start_punch(d, counter_id, true)


func _maybe_cut(d: FighterState, side: int, quality: float, is_power: bool) -> bool:
	if float(d.cut[side]) > 0.0:
		d.bleed[side] = minf(100.0, float(d.bleed[side]) + cfg.f("damage", "bleed_on_hit") * quality)
		if rng.randf() < cfg.f("damage", "cut_worsen_chance"):
			d.cut[side] = minf(100.0, float(d.cut[side]) + rng.randf_range(2.0, 7.0))
		return false
	if not is_power:
		return false
	var chance := cfg.f("damage", "cut_chance") * quality * (1.0 + float(d.swelling[side]) / 60.0)
	if rng.randf() < chance:
		var severity := rng.randf_range(cfg.f("damage", "cut_severity_min", 10.0), cfg.f("damage", "cut_severity_max", 25.0))
		d.cut[side] = severity
		d.bleed[side] = severity
		return true
	return false


# --- Clinch -----------------------------------------------------------------

func _try_clinch(f: FighterState, o: FighterState) -> void:
	if o.action == "down" or f.pos.distance_to(o.pos) > 1.0:
		return
	# A sharp opponent can fend it off.
	if not o.is_hurt() and rng.randf() < 0.25 * o.profile.attr("balance"):
		return
	_clinch_ticks = rng.randi_range(cfg.i("ai", "clinch_ticks_min", 15), cfg.i("ai", "clinch_ticks_max", 30))
	for fighter in fighters:
		_go_idle(fighter, 0)
		fighter.action = "clinch"
		fighter.move_dir = Vector2.ZERO
		fighter.guarding = false
	_emit({"type": "clinch", "initiator": f.index})


func _step_clinch() -> void:
	_clinch_ticks -= 1
	if _clinch_ticks > 0:
		return
	# Referee breaks them and steps them apart.
	var a := fighters[0]
	var b := fighters[1]
	var dir := (b.pos - a.pos).normalized() if a.pos.distance_to(b.pos) > 0.001 else Vector2.RIGHT
	var mid := (a.pos + b.pos) * 0.5
	a.pos = mid - dir * 0.7
	b.pos = mid + dir * 0.7
	for fighter in fighters:
		_go_idle(fighter, 5)
	_emit({"type": "break"})


# --- Knockdowns and stoppages -----------------------------------------------

func _knockdown(victim: FighterState, attacker: FighterState, impact: float) -> void:
	victim.knockdowns_round += 1
	victim.knockdowns_total += 1
	attacker.add_stat("knockdowns")
	_go_idle(attacker, 0)
	attacker.move_dir = Vector2.ZERO
	_go_idle(victim, 0)
	victim.action = "down"
	victim.move_dir = Vector2.ZERO
	victim.hurt_ticks = 0
	victim.confidence = maxf(0.0, victim.confidence - 15.0)
	victim.composure = maxf(0.0, victim.composure - 10.0)
	attacker.confidence = minf(100.0, attacker.confidence + 8.0)
	_clinch_ticks = 0

	var p_up := 0.55 + 0.5 * victim.profile.attr("heart") + 0.3 * victim.profile.attr("recovery")
	p_up -= victim.head_damage / 140.0
	p_up -= 0.18 * float(victim.knockdowns_round - 1)
	p_up -= maxf(0.0, minf(impact, 30.0) - cfg.f("knockdown", "kd_threshold")) / 30.0
	p_up -= 0.2 * (1.0 - victim.stam_frac())
	p_up = clampf(p_up, 0.03, 0.97)
	_getup_count = rng.randi_range(4, 9) if rng.randf() < p_up else 0

	_down_index = victim.index
	_count_ticks = 0
	phase = Phase.COUNT
	_emit({"type": "knockdown", "fighter": victim.index, "by": attacker.index, "gets_up": _getup_count > 0})


func _step_count() -> void:
	_count_ticks += 1
	if _count_ticks % TICKS_PER_SECOND != 0:
		return
	var count := int(_count_ticks / float(TICKS_PER_SECOND))
	var victim := fighters[_down_index]
	_emit({"type": "count", "fighter": victim.index, "count": count})

	if _getup_count == 0:
		if count >= 10:
			_finish(1 - victim.index, "KO", "")
		return

	if count == _getup_count:
		victim.action = "idle"
		_emit({"type": "getup", "fighter": victim.index})
	if count < maxi(_getup_count, cfg.i("knockdown", "mandatory_count", 8)):
		return

	# Mandatory count done: the referee decides whether he can continue.
	var rule := cfg.i("knockdown", "three_knockdown_rule", 3)
	if (rule > 0 and victim.knockdowns_round >= rule) or victim.head_damage >= cfg.f("referee", "stop_head_damage", 90.0):
		_finish(1 - victim.index, "TKO", "referee")
		return
	var other := fighters[1 - victim.index]
	var dir := (victim.pos - other.pos).normalized() if victim.pos.distance_to(other.pos) > 0.001 else Vector2.RIGHT
	other.pos = victim.pos - dir * 1.8
	var limit := _ring_half - 0.3
	other.pos = Vector2(clampf(other.pos.x, -limit, limit), clampf(other.pos.y, -limit, limit))
	victim.hurt_ticks = cfg.i("knockdown", "post_kd_hurt_ticks", 20)
	victim.unanswered = 0
	_go_idle(victim, 6)
	_go_idle(other, 4)
	_down_index = -1
	phase = Phase.ROUND
	_emit({"type": "resume"})


func _check_referee() -> void:
	for f in fighters:
		if f.is_hurt() and f.unanswered >= cfg.i("referee", "unanswered_stop", 6):
			_finish(1 - f.index, "TKO", "referee")
			return
		if maxf(float(f.bleed[0]), float(f.bleed[1])) >= cfg.f("referee", "bleed_stop", 96.0):
			_finish(1 - f.index, "TKO", "doctor")
			return


func _doctor_stops(f: FighterState) -> bool:
	for side in 2:
		var concern := 0.5 * float(f.cut[side]) + 0.5 * float(f.bleed[side])
		if concern >= cfg.f("referee", "doctor_cut_concern", 80.0):
			return true
		if f.effective_swelling(side) >= cfg.f("referee", "doctor_swelling", 90.0):
			return true
	return false


# --- Scoring and results ----------------------------------------------------

func _end_round() -> void:
	var a := fighters[0]
	var b := fighters[1]
	var cards := []
	for judge in judges:
		var card := judge.score_round(a.round_stats, b.round_stats, a.knockdowns_round, b.knockdowns_round, cfg)
		cards.append({"judge": judge.judge_name, "official": judge.official, "card": card})
	_emit({"type": "round_end", "cards": cards})

	if round_number >= total_rounds:
		_finish_decision()
		return
	for fighter in fighters:
		_go_idle(fighter, 0)
		fighter.move_dir = Vector2.ZERO
		CornerEffects.natural_recovery(fighter, cfg)
	phase = Phase.BREAK
	_emit({"type": "break_start"})


func _finish_decision() -> void:
	var votes := [0, 0]
	for judge in official_judges():
		var ta := judge.total(0)
		var tb := judge.total(1)
		if ta > tb:
			votes[0] += 1
		elif tb > ta:
			votes[1] += 1
	var winner := -1
	var method := "Draw"
	for n in 2:
		var other: int = votes[1 - n]
		if votes[n] > other and votes[n] >= 2:
			winner = n
			if votes[n] == 3:
				method = "UD"
			elif other == 1:
				method = "SD"
			else:
				method = "MD"
	_finish(winner, method, "")


func _finish(winner: int, method: String, detail: String) -> void:
	phase = Phase.FINISHED
	var scorecards := []
	for judge in judges:
		scorecards.append({
			"judge": judge.judge_name, "official": judge.official,
			"rounds": judge.cards.duplicate(true),
			"totals": [judge.total(0), judge.total(1)],
		})
	result = {
		"winner": winner,
		"method": method,
		"detail": detail,
		"round": round_number,
		"time": float(round_ticks) * TICK_SECONDS,
		"scheduled_rounds": total_rounds,
		"seed": seed_value,
		"scorecards": scorecards,
		"stats": [fighters[0].total_stats.duplicate(), fighters[1].total_stats.duplicate()],
		"knockdowns_suffered": [fighters[0].knockdowns_total, fighters[1].knockdowns_total],
		"checksum": checksum,
	}
	var stopped := method.contains("KO")
	result["wear"] = [InjuryRecord.wear_of(fighters[0]), InjuryRecord.wear_of(fighters[1])]
	result["medical"] = [
		Medical.report(fighters[0], stopped and winner == 1, seed_value),
		Medical.report(fighters[1], stopped and winner == 0, seed_value),
	]
	_emit({"type": "fight_end", "winner": winner, "method": method, "detail": detail})
	result["checksum"] = checksum


func _emit(ev: Dictionary) -> void:
	ev["tick"] = tick_count
	ev["round"] = round_number
	ev["time"] = float(round_ticks) * TICK_SECONDS
	checksum = hash(str(checksum) + str(ev))
	if keep_events:
		events.append(ev)
