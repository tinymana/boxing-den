extends SceneTree
## Headless batch runner: simulates many fights with no rendering and prints
## aggregate statistics. This is the balance tool, and the same path the
## background league simulation will use.
##
## Usage (run `godot --headless --import` once first so class names resolve):
##   godot --headless -s tools/headless_sim.gd -- --fights 500 --seed 1 --rounds 3 --a vale --b brask

func _init() -> void:
	var args := _parse_args()
	print(BatchReport.run(
		int(args.get("fights", "200")), int(args.get("seed", "1")), int(args.get("rounds", "3")),
		str(args.get("a", "vale")), str(args.get("b", "brask"))))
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
