extends Node
## Autoload "Game": settings carried between scenes, command-line arguments,
## and developer screenshot capture.

const SHOT_DIR := "res://test_output/shots"

var fighter_ids: Array[String] = ["vale", "brask"]
var player_index := 0
var rounds := 3
var fight_seed := 0
var auto_corner := false
var last_result: Dictionary = {}
var last_names: Array[String] = []

var args: Dictionary = {}
var _shot_times: Array[float] = []
var _quit_after := -1.0
var _started_ms := 0
var _elapsed := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for raw in OS.get_cmdline_user_args():
		if raw.begins_with("--"):
			var parts := raw.substr(2).split("=", true, 1)
			args[parts[0]] = parts[1] if parts.size() > 1 else "1"
	if args.has("seed"):
		fight_seed = int(args["seed"])
	if args.has("player"):
		player_index = clampi(int(args["player"]), 0, 1)
	if args.has("fighters"):
		var picked: Array[String] = []
		for piece in str(args["fighters"]).split(",", false):
			picked.append(piece)
		if picked.size() == 2:
			fighter_ids = picked
	if args.has("rounds"):
		rounds = int(args["rounds"])
	auto_corner = args.has("autocorner")
	for piece in str(args.get("shots", "")).split(",", false):
		_shot_times.append(float(piece))
	_quit_after = float(args.get("quit-after", "-1"))
	_started_ms = Time.get_ticks_msec()
	if args.has("lowfx"):
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	# Debug runs from the editor host the developer helper (see tools/dev_agent.gd),
	# so tests and screenshots can be started from files while the game is open.
	if OS.is_debug_build() and not args.has("no-agent") and ResourceLoader.exists("res://tools/dev_agent.gd"):
		var agent: Node = (load("res://tools/dev_agent.gd") as GDScript).new()
		agent.set("embedded", true)
		add_child(agent)


func arg(key: String, fallback: String = "") -> String:
	return str(args.get(key, fallback))


func has_arg(key: String) -> bool:
	return args.has(key)


func goto(scene_path: String) -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(scene_path)


func new_seed() -> int:
	fight_seed = int(Time.get_unix_time_from_system()) % 1000000 + randi() % 1000
	return fight_seed


func _process(delta: float) -> void:
	if _shot_times.is_empty() and _quit_after < 0.0:
		return
	# Game time, not wall-clock time, so captures land on the same moment on any machine.
	_elapsed += delta
	var elapsed := _elapsed
	if not _shot_times.is_empty() and elapsed >= _shot_times[0]:
		var stamp: float = _shot_times.pop_front()
		_capture("%s_%05.1f" % [arg("shot-name", "shot"), stamp])
	if _quit_after >= 0.0 and elapsed >= _quit_after and _shot_times.is_empty():
		_quit_after = -1.0
		await RenderingServer.frame_post_draw
		get_tree().quit()


func _capture(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.resize(1280, int(1280.0 * float(image.get_height()) / float(image.get_width())), Image.INTERPOLATE_BILINEAR)
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	image.save_jpg(SHOT_DIR + "/" + file_name + ".jpg", 0.85)
