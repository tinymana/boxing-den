extends SceneTree
## Headless batch runner: simulates many fights with no rendering and prints
## aggregate statistics. This is the balance tool, and the same path the
## background league simulation will use.
##
## Usage (run `godot --headless --import` once first so class names resolve):
##   godot --headless -s tools/headless_sim.gd -- --fights 500 --seed 1 --rounds 3 --a vale --b brask

func _init() -> void:
	var args := _parse_args()
	var fights := int(args.get("fights", "200"))
	var first_seed := int(args.get("seed", "1"))
	var rounds := int(args.get("rounds", "3"))
	var id_a := str(args.get("a", "vale"))
	var id_b := str(args.get("b", "brask"))

	var cfg := SimConfig.load_from()
	var wins := [0, 0]
	var draws := 0
	var methods := {}
	var totals := [{}, {}]
	var knockdowns := 0
	var rounds_fought := 0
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
		for side in 2:
			knockdowns += int(result["knockdowns_suffered"][side])
			var stats: Dictionary = result["stats"][side]
			for key: String in stats:
				totals[side][key] = float(totals[side].get(key, 0.0)) + float(stats[key])

	var elapsed := float(Time.get_ticks_msec() - started) / 1000.0
	var names := [FightSetup.load_fighter(id_a).display_name(), FightSetup.load_fighter(id_b).display_name()]
	print("BOXING DEN headless simulation")
	print("%d fights, %d scheduled rounds, seeds %d..%d, %.2f s (%.1f fights/s)" % [fights, rounds, first_seed, first_seed + fights - 1, elapsed, float(fights) / maxf(elapsed, 0.001)])
	for side in 2:
		print("  %s: %d wins (%.1f%%)" % [names[side], wins[side], 100.0 * float(wins[side]) / float(fights)])
	print("  Draws: %d (%.1f%%)" % [draws, 100.0 * float(draws) / float(fights)])
	print("  Methods: %s" % str(methods))
	print("  Knockdowns per fight: %.2f" % (float(knockdowns) / float(fights)))
	print("  Average rounds fought: %.2f" % (float(rounds_fought) / float(fights)))
	for side in 2:
		var t: Dictionary = totals[side]
		var per_round := maxf(float(rounds_fought), 1.0)
		var thrown := float(t.get("thrown", 0.0))
		var landed := float(t.get("landed", 0.0))
		print("  %s per round: %.1f thrown, %.1f landed (%.0f%%), %.1f power landed, %.1f body landed" % [
			names[side], thrown / per_round, landed / per_round,
			100.0 * landed / maxf(thrown, 1.0),
			float(t.get("power_landed", 0.0)) / per_round,
			float(t.get("body_landed", 0.0)) / per_round,
		])
	quit(0)


func _parse_args() -> Dictionary:
	var out := {}
	var args := OS.get_cmdline_user_args()
	var n := 0
	while n < args.size():
		if args[n].begins_with("--") and n + 1 < args.size():
			out[args[n].substr(2)] = args[n + 1]
			n += 2
		else:
			n += 1
	return out
