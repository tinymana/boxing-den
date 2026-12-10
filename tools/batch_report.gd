class_name BatchReport
extends RefCounted
## Simulates many fights with no rendering and returns aggregate statistics as
## text. This is the balance tool, and the same path background league fights
## will use.

static func run(fights: int, first_seed: int, rounds: int, id_a: String, id_b: String) -> String:
	var out: Array[String] = []
	var cfg := SimConfig.load_from()
	var wins := [0, 0]
	var draws := 0
	var methods := {}
	var totals := [{}, {}]
	var knockdowns := 0
	var rounds_fought := 0
	var fights_with_cut := 0
	var started := Time.get_ticks_msec()

	for n in fights:
		var sim := FightSetup.create(id_a, id_b, first_seed + n, rounds, cfg)
		sim.keep_events = false
		var result := sim.run_to_end()
		var winner := int(result["winner"])
		if winner < 0:
			draws += 1
		else:
			wins[winner] += 1
		var label := str(result["method"])
		if str(result["detail"]) != "":
			label += " (%s)" % result["detail"]
		methods[label] = int(methods.get(label, 0)) + 1
		rounds_fought += int(result["round"])
		var any_cut := false
		for fighter in sim.fighters:
			if float(fighter.cut[0]) > 0.0 or float(fighter.cut[1]) > 0.0:
				any_cut = true
		if any_cut:
			fights_with_cut += 1
		for side in 2:
			knockdowns += int(result["knockdowns_suffered"][side])
			var stats: Dictionary = result["stats"][side]
			for key: String in stats:
				totals[side][key] = float(totals[side].get(key, 0.0)) + float(stats[key])

	var elapsed := float(Time.get_ticks_msec() - started) / 1000.0
	var names := [FightSetup.load_fighter(id_a).display_name(), FightSetup.load_fighter(id_b).display_name()]
	out.append("BOXING DEN headless simulation")
	out.append("%d fights, %d scheduled rounds, seeds %d..%d, %.2f s (%.1f fights/s)" % [fights, rounds, first_seed, first_seed + fights - 1, elapsed, float(fights) / maxf(elapsed, 0.001)])
	for side in 2:
		out.append("  %s: %d wins (%.1f%%)" % [names[side], wins[side], 100.0 * float(wins[side]) / float(fights)])
	out.append("  Draws: %d (%.1f%%)" % [draws, 100.0 * float(draws) / float(fights)])
	out.append("  Methods: %s" % str(methods))
	out.append("  Knockdowns per fight: %.2f" % (float(knockdowns) / float(fights)))
	out.append("  Fights in which a boxer was cut: %d (%.0f%%)" % [fights_with_cut, 100.0 * float(fights_with_cut) / float(fights)])
	out.append("  Average rounds fought: %.2f" % (float(rounds_fought) / float(fights)))
	for side in 2:
		var t: Dictionary = totals[side]
		var per_round := maxf(float(rounds_fought), 1.0)
		var thrown := float(t.get("thrown", 0.0))
		var landed := float(t.get("landed", 0.0))
		out.append("  %s per round: %.1f thrown, %.1f landed (%.0f%%), %.1f power landed, %.1f body landed" % [
			names[side], thrown / per_round, landed / per_round,
			100.0 * landed / maxf(thrown, 1.0),
			float(t.get("power_landed", 0.0)) / per_round,
			float(t.get("body_landed", 0.0)) / per_round,
		])
	return "\n".join(out)
