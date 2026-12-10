class_name BoxingAI
extends RefCounted
## Decides what a boxer does next. Pure logic: reads fighter state, returns a
## decision, and leaves applying it to FightSim. Behaviour comes from the
## boxer's attributes, style tendencies, condition and corner instructions —
## there are no per-fighter special cases.

## Returns {"action": "none" | "punch" | "clinch", "punches": Array[String],
##          "move": Vector2, "guard": bool}
static func decide(me: FighterState, opp: FighterState, rng: RandomNumberGenerator, cfg: SimConfig) -> Dictionary:
	var decision := {"action": "none", "punches": [], "move": Vector2.ZERO, "guard": false}
	var distance := me.pos.distance_to(opp.pos)
	var stam := me.stam_frac()
	var ring_iq := me.profile.attr("ring_intelligence")

	decision["move"] = _movement(me, opp, rng, cfg)

	# Hurt: survive. Smart, composed boxers tie up; others cover and back off.
	if me.is_hurt():
		var poise := 0.5 * clampf(me.composure / 100.0, 0.0, 1.0) + 0.5 * ring_iq
		if distance < 0.95 and rng.randf() < cfg.f("ai", "clinch_hurt") + 0.45 * poise:
			decision["action"] = "clinch"
		else:
			decision["guard"] = true
			decision["move"] = _retreat(me, opp)
		return decision

	var aggression := me.tendency("aggression")
	var volume := me.tendency("punch_volume")
	var conservation := me.tendency("conservation")
	var defense := me.tendency("defense")
	var ko_urgency := me.tendency("ko_urgency")

	var p_attack := cfg.f("ai", "base_attack")
	p_attack += cfg.f("ai", "aggression_weight") * aggression
	p_attack += cfg.f("ai", "volume_weight") * volume
	p_attack -= cfg.f("ai", "conservation_weight") * conservation
	p_attack -= cfg.f("ai", "defense_weight") * defense
	p_attack *= 0.45 + 0.55 * stam
	if conservation > 0.0 and stam < 0.5:
		p_attack *= 1.0 - 0.4 * conservation
	p_attack *= 0.85 + 0.3 * clampf(me.confidence / 100.0, 0.0, 1.0)
	if opp.is_hurt():
		# Killer instinct: smell blood and let the hands go.
		p_attack += cfg.f("ai", "finish_bonus") * (1.0 + ko_urgency) + 0.1 * maxf(aggression, 0.0)
	if me.fire > 0:
		p_attack += cfg.f("ai", "exchange_attack", 0.3) * (0.5 + 0.5 * stam)        # letting his hands go
	p_attack = clampf(p_attack, 0.04, 0.92)

	var options := _punch_weights(me, opp, distance, rng, cfg)
	if not options.is_empty() and rng.randf() < p_attack:
		decision["action"] = "punch"
		decision["punches"] = _build_combination(me, options, rng, cfg)
		return decision

	# Tired and smothered: tie up for a breather.
	if distance < 0.8 and rng.randf() < cfg.f("ai", "clinch_tired") * (1.0 - stam) * 2.0:
		decision["action"] = "clinch"
		return decision

	decision["guard"] = rng.randf() < 0.5 + 0.4 * defense
	return decision


## Relative weight of every punch that can reach from this distance.
static func _punch_weights(me: FighterState, opp: FighterState, distance: float, rng: RandomNumberGenerator, cfg: SimConfig) -> Dictionary:
	var weights := {}
	var target := me.tendency("target")
	var ko_urgency := me.tendency("ko_urgency")
	var stam := me.stam_frac()
	# Ring intelligence gates whether the boxer notices what is working.
	var reads_opponent := rng.randf() < me.profile.attr("ring_intelligence")
	var weak_side := -1
	if reads_opponent:
		for side in 2:
			if opp.effective_swelling(side) + float(opp.bleed[side]) > 30.0:
				weak_side = side

	for id: String in me.punch_mix:
		var punch := cfg.punch(id)
		if punch.is_empty() or not me.in_punch_range(id, distance):
			continue
		var w := float(me.punch_mix[id])
		var is_body: bool = punch["target"] == "body"
		var is_power: bool = punch["power"]
		w *= (1.0 - 0.6 * target) if is_body else (1.0 + 0.6 * target)
		if is_power:
			w *= (1.0 + 0.5 * ko_urgency) * (0.55 + 0.45 * stam)
		else:
			w *= 1.0 - 0.3 * ko_urgency
		if reads_opponent:
			if is_body and (opp.body_damage > 35.0 or opp.guarding):
				w *= 1.5
			if not is_body and weak_side >= 0 and me.hit_side(str(punch["hand"])) == weak_side:
				w *= 1.5
		if w > 0.0:
			weights[id] = w
	return weights


static func _build_combination(me: FighterState, options: Dictionary, rng: RandomNumberGenerator, cfg: SimConfig) -> Array:
	var punches: Array = []
	var p_more := cfg.f("ai", "combo_base") + cfg.f("ai", "combo_skill") * me.profile.attr("combination") * (0.5 + 0.25 * (me.tendency("punch_volume") + 1.0))
	if me.fire > 0:
		p_more += 0.2
	p_more *= 0.4 + 0.6 * me.stam_frac()
	var max_len := cfg.i("ai", "combo_max", 4)
	var last_hand := ""
	while punches.size() < max_len:
		var adjusted := {}
		for id: String in options:
			var w := float(options[id])
			var hand := str(cfg.punch(id)["hand"])
			if last_hand != "":
				# Combinations flow by alternating hands and sitting down on power shots.
				w *= 1.7 if hand != last_hand else 0.5
				if not bool(cfg.punch(id)["power"]):
					w *= 0.6
			adjusted[id] = w
		var pick := _weighted_pick(adjusted, rng)
		punches.append(pick)
		last_hand = str(cfg.punch(pick)["hand"])
		if rng.randf() > p_more:
			break
	return punches


static func _weighted_pick(weights: Dictionary, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for id: String in weights:
		total += float(weights[id])
	var roll := rng.randf() * total
	var chosen := ""
	for id: String in weights:
		chosen = id
		roll -= float(weights[id])
		if roll <= 0.0:
			break
	return chosen


## Best counter available from this distance, or "" if nothing reaches.
static func pick_counter(me: FighterState, distance: float, rng: RandomNumberGenerator, cfg: SimConfig) -> String:
	var weights := {}
	for id: String in me.punch_mix:
		var punch := cfg.punch(id)
		if punch.is_empty() or not bool(punch["power"]) or not me.in_punch_range(id, distance):
			continue
		weights[id] = float(me.punch_mix[id])
	if weights.is_empty():
		return ""
	return _weighted_pick(weights, rng)


static func _movement(me: FighterState, opp: FighterState, rng: RandomNumberGenerator, cfg: SimConfig) -> Vector2:
	var to_opp := opp.pos - me.pos
	var distance := to_opp.length()
	var toward := to_opp / maxf(distance, 0.001)
	var lateral := Vector2(-toward.y, toward.x) * float(me.circle_dir)
	var preferred := me.preferred_distance()
	var ring_pos := me.tendency("ring_position")

	# Close or open the gap to the preferred fighting distance.
	var radial := clampf((distance - preferred) / 0.35, -1.0, 1.0)
	var move := toward * radial
	# Circle. Boxers told to stay off the ropes circle more.
	move += lateral * (0.25 + 0.45 * maxf(0.0, -ring_pos))

	# Cutting off the ring: step to the spot between the opponent and the
	# centre, so their only way out is backwards into the ropes.
	if ring_pos > 0.0 and opp.pos.length() > 0.3:
		var cutoff := opp.pos - opp.pos.normalized() * preferred
		var to_cutoff := cutoff - me.pos
		if to_cutoff.length() > 0.05:
			move = move.lerp(to_cutoff.normalized(), ring_pos * 0.7)

	# Backing into the ropes: slide out sideways instead.
	var half := cfg.f("fight", "ring_half_size", 2.9)
	var edge := maxf(absf(me.pos.x), absf(me.pos.y))
	if edge > half - 0.8 and radial < 0.0:
		move = move * 0.3 + lateral * 0.8 - me.pos.normalized() * 0.5
	elif edge > half - 0.75:
		move += -me.pos.normalized() * 0.6 + lateral * 0.4      # work back off the ropes toward the centre

	if rng.randf() < 0.04:
		me.circle_dir = -me.circle_dir
	# Rhythm. Nobody glides round the ring non-stop: a boxer sets his feet, then takes a
	# step or two, then sets again. While set he only moves if the range is badly wrong
	# or he is being walked onto the ropes.
	me.foot_ticks -= 1
	if me.foot_ticks <= 0:
		me.foot_set = not me.foot_set
		var busy := me.profile.attr("footwork")               # good movers set for less time
		me.foot_ticks = rng.randi_range(6, 15) - int(busy * 4.0) if me.foot_set else rng.randi_range(4, 8)
	var range_error := absf(distance - preferred)
	var patience := 0.3 if preferred >= me.arm_range() * 0.95 else 0.15      # a pressure fighter keeps coming
	if me.fire > 0 and distance > preferred - 0.05:
		return (toward * 0.8 + lateral * 0.2).limit_length(1.0) if distance > preferred + 0.05 else Vector2.ZERO       # stands his ground and trades
	var crowded := distance < preferred - 0.1              # he is inside my range: give ground now
	if me.foot_set and range_error < patience and not crowded and edge < half - 0.75:          # never settle with his back near the ropes
		return Vector2.ZERO
	if range_error < 0.1:
		move -= toward * radial                              # close enough: no in-and-out shuffling
	return move.limit_length(1.0)


static func _retreat(me: FighterState, opp: FighterState) -> Vector2:
	var away := (me.pos - opp.pos).normalized()
	var lateral := Vector2(-away.y, away.x) * float(me.circle_dir)
	var move := away * 0.8 + lateral * 0.5
	if me.on_ropes():
		move = lateral * 0.9 - me.pos.normalized() * 0.6
	return move.limit_length(1.0)
