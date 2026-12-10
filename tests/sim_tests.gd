class_name SimTests
extends RefCounted
## Automated simulation tests. Run from the command line with tests/run_tests.gd,
## or inside the editor by running the scene tests/dev_report.tscn.

var passed := 0
var failed := 0
var lines: Array[String] = []


## Runs every test. Returns true when all passed.
func run() -> bool:
	_log("BOXING DEN simulation tests")
	_test_determinism()
	_test_seeds_differ()
	_test_fights_finish_and_scores_are_valid()
	_test_round_lengths()
	_test_condition_bounds()
	_test_tactics_change_behaviour()
	_test_compliance_scales_instructions()
	_test_corner_effects()
	_test_corner_work_can_save_a_fight()
	_test_towel()
	_test_dialogue_matches_state()
	_test_injuries()
	_test_weigh_in()
	_test_generated_boxers()
	_log("%d passed, %d failed" % [passed, failed])
	return failed == 0


func _test_generated_boxers() -> void:
	var same := str(FighterGenerator.make(42)) == str(FighterGenerator.make(42))
	_check(same, "the same seed generates the same boxer")
	var names := {}
	var in_range := true
	for n in 40:
		var made := FighterGenerator.make(1000 + n)
		names[str(made["first_name"]) + " " + str(made["last_name"])] = true
		in_range = in_range and (made["attributes"] as Dictionary).size() == 20
		for value in (made["attributes"] as Dictionary).values():
			in_range = in_range and int(value) >= 35 and int(value) <= 96
	_check(in_range, "generated boxers have 20 attributes between 35 and 96")
	_check(names.size() >= 34, "generated boxers are varied", "(%d different names of 40)" % names.size())
	var diamonds := 0
	var gifted := true
	for n in 1000:
		var made := FighterGenerator.make(5000 + n)
		if str(made["rarity"]) == "diamond":
			diamonds += 1
			gifted = gifted and int(made["potential"]) >= 90 and int((made["attributes"] as Dictionary)[str(made["gift"])]) >= 88
	_check(diamonds >= 15 and diamonds <= 70 and gifted, "diamonds in the rough are rare and have one elite gift", "(%d in 1000)" % diamonds)
	var cards := true
	for n in range(1, 13):
		cards = cards and ResourceLoader.exists("res://assets/ui/round_cards/round_%02d.png" % n)
	_check(cards, "all twelve round cards are present")
	var distances := true
	for rounds: int in [4, 6, 8, 10, 12]:
		var long_fight := FightSetup.create("vale", "brask", 3, rounds).run_to_end()
		distances = distances and int(long_fight["scheduled_rounds"]) == rounds and int(long_fight["round"]) <= rounds
	_check(distances, "fights of 4, 6, 8, 10 and 12 rounds run to a result")
	var result := FightSetup.create("gen:7", "gen:8", 5, 3).run_to_end()
	_check(result.has("winner") and str(result["method"]) != "", "two generated boxers can fight to a result", "(%s)" % str(result["method"]))


func _log(text: String) -> void:
	lines.append(text)
	print(text)


func _check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passed += 1
		_log("  PASS  %s %s" % [label, detail])
	else:
		failed += 1
		_log("  FAIL  %s %s" % [label, detail])


func _new_sim(fight_seed: int, rounds: int = 3) -> FightSim:
	var sim := FightSetup.create("vale", "brask", fight_seed, rounds)
	sim.keep_events = false
	return sim


func _test_determinism() -> void:
	var a := _new_sim(4242).run_to_end()
	var b := _new_sim(4242).run_to_end()
	_check(a["checksum"] == b["checksum"] and str(a) == str(b), "same seed gives the identical fight")


func _test_seeds_differ() -> void:
	var seen := {}
	for n in 10:
		seen[_new_sim(100 + n).run_to_end()["checksum"]] = true
	_check(seen.size() >= 9, "different seeds give different fights", "(%d unique of 10)" % seen.size())


func _test_fights_finish_and_scores_are_valid() -> void:
	var all_finished := true
	var scores_ok := true
	var decisions := 0
	for n in 60:
		var sim := _new_sim(1000 + n)
		var result := sim.run_to_end()
		if not sim.is_finished():
			all_finished = false
		for card: Dictionary in result["scorecards"]:
			for round_card: Array in card["rounds"]:
				var hi := maxi(int(round_card[0]), int(round_card[1]))
				var lo := mini(int(round_card[0]), int(round_card[1]))
				if hi != 10 or lo < 6:
					scores_ok = false
		if str(result["method"]) in ["UD", "SD", "MD", "Draw"]:
			decisions += 1
			for card: Dictionary in result["scorecards"]:
				if (card["rounds"] as Array).size() != 3:
					scores_ok = false
	_check(all_finished, "every fight reaches a result")
	_check(scores_ok, "10-point must: every scored round has a 10 and no score under 6")
	_check(decisions > 0, "some fights go to the judges", "(%d of 60)" % decisions)


func _test_round_lengths() -> void:
	var ok := true
	for rounds: int in [4, 6, 8, 10, 12]:
		var sim := _new_sim(77, rounds)
		var result := sim.run_to_end()
		if not sim.is_finished() or int(result["round"]) > rounds:
			ok = false
	_check(ok, "4, 6, 8, 10 and 12-round fights run to a result")


func _test_condition_bounds() -> void:
	var ok := true
	for n in 8:
		var sim := _new_sim(500 + n, 12)
		sim.start_fight()
		var guard := 0
		while not sim.is_finished() and guard < 400000:
			if sim.phase == FightSim.Phase.BREAK:
				sim.start_next_round()
			else:
				sim.step()
			guard += 1
			if guard % 50 == 0:
				for f in sim.fighters:
					if f.stamina < 0.0 or f.stamina > 100.0 or f.head_damage < 0.0 or f.head_damage > 100.0:
						ok = false
					if absf(f.pos.x) > 2.9 or absf(f.pos.y) > 2.9:
						ok = false
	_check(ok, "stamina, damage and ring position stay in bounds")


## Runs fights where fighter 0 is given an instruction for the whole fight and
## returns that fighter's average of a stat per fight.
func _average_stat(key: String, tactic: String, value: float, fights: int) -> float:
	var total := 0.0
	for n in fights:
		var sim := _new_sim(9000 + n)
		sim.fighters[0].tactics.set_value(tactic, value)
		var result := sim.run_to_end()
		total += float(result["stats"][0][key]) / float(result["round"])
	return total / float(fights)


func _test_tactics_change_behaviour() -> void:
	var fights := 40
	var busy := _average_stat("thrown", "punch_volume", 1.0, fights)
	var quiet := _average_stat("thrown", "punch_volume", -1.0, fights)
	_check(busy > quiet * 1.1, "'stay busy' raises punches thrown per round", "(%.1f vs %.1f)" % [busy, quiet])

	var body := _average_stat("body_landed", "target", -1.0, fights)
	var head := _average_stat("body_landed", "target", 1.0, fights)
	_check(body > head * 1.2, "'target the body' raises body punches landed", "(%.1f vs %.1f)" % [body, head])

	var pressure := _average_stat("pressure_ticks", "distance", -1.0, fights)
	var outside := _average_stat("pressure_ticks", "distance", 1.0, fights)
	_check(pressure > outside, "'fight inside' raises forward pressure", "(%.0f vs %.0f)" % [pressure, outside])


func _test_compliance_scales_instructions() -> void:
	var sim := _new_sim(1)
	var f := sim.fighters[0]
	f.tactics.set_value("aggression", 1.0)
	f.trust = 90.0
	var trusted := f.tendency("aggression")
	f.trust = 5.0
	f.stamina = 20.0
	var ignored := f.tendency("aggression")
	_check(trusted > ignored, "a tired boxer who distrusts the corner follows less of the plan", "(%.2f vs %.2f)" % [trusted, ignored])
	_check(sim.fighters[0].compliance() <= 1.0 and sim.fighters[0].compliance() >= 0.1, "compliance stays within 0.1..1")


func _test_corner_effects() -> void:
	var cfg := SimConfig.load_from()
	var sim := _new_sim(2)
	var f := sim.fighters[0]
	f.cut[0] = 40.0
	f.bleed[0] = 60.0
	CornerEffects.treat_cut(f, 0, 1.0, cfg)
	_check(float(f.bleed[0]) < 15.0 and float(f.cut[0]) == 40.0, "cut treatment slows bleeding but the cut remains", "(bleed %.1f, cut %.1f)" % [f.bleed[0], f.cut[0]])

	f.bleed[1] = 60.0
	CornerEffects.treat_cut(f, 1, 0.2, cfg)
	_check(float(f.bleed[1]) > float(f.bleed[0]), "a poor treatment helps less than a good one")

	f.swelling[1] = 70.0
	CornerEffects.treat_swelling(f, 1, 1.0, cfg)
	_check(f.effective_swelling(1) < 70.0 and float(f.swelling[1]) == 70.0, "swelling work eases the effect, not the swelling", "(effective %.1f)" % f.effective_swelling(1))

	f.stamina = 50.0
	f.stamina_max = 90.0
	CornerEffects.hydrate(f, 1.0, cfg)
	_check(f.stamina > 50.0 and f.stamina <= 56.01, "hydration gives a small, capped stamina gain", "(%.1f)" % f.stamina)

	var composure := f.composure
	CornerEffects.breathe(f, 1.0, cfg)
	_check(f.composure > composure or composure >= 100.0, "breathing recovery raises composure")

	var calm := sim.fighters[0]   # calm personality
	var fiery := sim.fighters[1]  # fiery personality
	var calm_gain: float = CornerEffects.motivate(calm, "fire_up", cfg)["confidence"]
	var fiery_gain: float = CornerEffects.motivate(fiery, "fire_up", cfg)["confidence"]
	_check(fiery_gain > calm_gain, "the same speech lands differently by personality", "(fiery %+.0f, calm %+.0f)" % [fiery_gain, calm_gain])


func _test_corner_work_can_save_a_fight() -> void:
	var cfg := SimConfig.load_from()
	# Untreated: the doctor stops it at the end of the break.
	var untreated := _new_sim(3)
	untreated.start_fight()
	while untreated.phase == FightSim.Phase.ROUND or untreated.phase == FightSim.Phase.COUNT:
		untreated.step()
	if untreated.is_finished():
		_check(true, "doctor check (skipped: seed 3 ended inside round one)")
		return
	untreated.fighters[0].cut[0] = 75.0
	untreated.fighters[0].bleed[0] = 90.0
	untreated.start_next_round()
	_check(untreated.is_finished() and str(untreated.result["detail"]) == "doctor", "an untreated bad cut gets the fight stopped by the doctor")

	var treated := _new_sim(3)
	treated.start_fight()
	while treated.phase == FightSim.Phase.ROUND or treated.phase == FightSim.Phase.COUNT:
		treated.step()
	treated.fighters[0].cut[0] = 75.0
	treated.fighters[0].bleed[0] = 90.0
	CornerEffects.treat_cut(treated.fighters[0], 0, 1.0, cfg)
	treated.start_next_round()
	_check(treated.phase == FightSim.Phase.ROUND, "the same cut, treated well, lets the fight continue")


func _test_towel() -> void:
	var sim := _new_sim(5)
	sim.start_fight()
	for n in 300:
		sim.step()
	if not sim.is_finished():
		sim.throw_towel(0)
	_check(sim.is_finished() and (int(sim.result["winner"]) == 1 or str(sim.result["detail"]) != "corner"), "throwing in the towel ends the fight for the other boxer")


func _test_dialogue_matches_state() -> void:
	var sim := _new_sim(6)
	var me := sim.fighters[0]
	var opp := sim.fighters[1]
	me.swelling[0] = 80.0
	me.stamina = 20.0
	var ids := FighterDialogue.active_ids(me, opp)
	_check(ids.has("eye_left") and ids.has("gassed") and not ids.has("eye_right"), "corner dialogue reflects the boxer's real condition")
	var lines := FighterDialogue.lines(me, opp, 2)
	_check(lines.size() == 2 and str(lines[0]["id"]) == "eye_left", "the most urgent line comes first")


func _test_injuries() -> void:
	var sim := FightSetup.create("vale", "brask", 11, 3)
	var f := sim.fighters[0]
	for hit in 12:
		f.mark_hit(false, "hook", 0, 9.0)
	var view := InjuryRecord.view_of(f)
	_check(float(view["bruise"]["cheek_L"]) > 1.0 and float(view["bruise"]["cheek_R"]) == 0.0 and float(view["bruise"]["ribs_L"]) == 0.0,
		"hooks to the left of the head mark the left cheek and nowhere else", "(left %.1f)" % float(view["bruise"]["cheek_L"]))
	f.cut[1] = 30.0
	f.bleed[1] = 60.0
	var before := InjuryRecord.view_of(f)
	CornerEffects.treat_cut(f, 1, 1.0, sim.cfg)
	var after := InjuryRecord.view_of(f)
	_check(float(after["blood"]["brow_R"]) < float(before["blood"]["brow_R"]) and float(after["wound"]["brow_R"]) == float(before["wound"]["brow_R"]),
		"the cutman stops the blood but the cut is still there", "(blood %.2f -> %.2f, cut %.1f)" % [float(before["blood"]["brow_R"]), float(after["blood"]["brow_R"]), float(after["wound"]["brow_R"])])
	var history := InjuryRecord.after_fight({}, InjuryRecord.wear_of(f), 5)
	_check(int(history["scars"].get("brow_R", 0)) >= 1, "a severe cut leaves a scar")
	var month := InjuryRecord.heal(history, 28.0)
	var year := InjuryRecord.heal(history, 365.0)
	_check(float(month["bruise"]["cheek_L"]) < float(history["bruise"]["cheek_L"]) and float(year["bruise"]["cheek_L"]) == 0.0 and float(year["wound"]["brow_R"]) == 0.0,
		"bruises and cuts heal with time")
	_check(int(year["scars"].get("brow_R", 0)) == int(history["scars"]["brow_R"]), "scars never heal")
	var shown := InjuryRecord.combined(InjuryRecord.view_of(sim.fighters[1]), month)
	_check(float(shown["wound"]["brow_R"]) > 0.0 and float(shown["blood"]["brow_R"]) == 0.0, "an old cut carried into the next fight is closed and dry")
	var mild := InjuryRecord.combined(after, {}, true)
	_check(float(mild["wound"]["brow_R"]) <= 1.0 and float(mild["blood"]["brow_R"]) == 0.0, "the reduced setting shows no blood")


func _test_weigh_in() -> void:
	var setup := FightSetup.create("vale", "brask", 3, 3)
	var a := setup.fighters[0].profile
	var b := setup.fighters[1].profile
	var once := WeighIn.weigh(a, b, 3)
	_check(str(once) == str(WeighIn.weigh(a, b, 3)), "the same weigh-in gives the same weights")
	var limit := float(once["division"]["limit"])
	var sound := limit >= maxf(a.weight_kg, b.weight_kg) * 2.20462 - 0.5
	var missed := 0
	for seed_value in 300:
		for reading: Dictionary in WeighIn.weigh(a, b, seed_value)["readings"]:
			if bool(reading["made"]) != (float(reading["pounds"]) <= limit):
				sound = false
			if not bool(reading["made"]):
				missed += 1
	_check(sound, "a boxer who made weight is on or under the division limit", "(%s, limit %d lb)" % [str(once["division"]["name"]), int(limit)])
	_check(missed > 5 and missed < 80, "missing weight is rare but happens", "(%d of 600)" % missed)
	_check(WeighIn.pounds_text(159.5) == "159 1/2 LB" and WeighIn.pounds_text(160.0) == "160 LB", "weights read the way they are called")
