extends Control
## Developer helper. While this scene is running it watches
## res://test_output/agent/cmd.json and, when a new command appears, starts a
## second copy of Godot on THIS project to run a test script, a scene, or an
## import, writing the log and exit code next to it. It can start nothing but
## Godot on this project. Close the window to stop it.
##
## cmd.json: {"id": "a1", "kind": "script" | "scene" | "import",
##            "target": "res://...", "headless": true, "args": ["--x=1"], "timeout": 300}

const DIR := "res://test_output/agent"

## True when hosted invisibly by the Game autoload (debug runs only).
var embedded := false
static var active := false

var _owner := false
var _last_id := ""
var _pid := -1
var _job: Dictionary = {}
var _started_ms := 0
var _poll := 0.0
var _label: Label


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	if not active:
		active = true
		_owner = true
		_last_id = str(_read_cmd().get("id", ""))
		_write(DIR + "/host.json", {"pid": OS.get_process_id(), "time": Time.get_datetime_string_from_system(), "godot": Engine.get_version_info()["string"]})
	if embedded:
		return
	OS.low_processor_usage_mode = true
	get_window().size = Vector2i(640, 200)
	get_window().title = "BOXING DEN dev agent"
	var backdrop := ColorRect.new()
	backdrop.color = Color.BLACK
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	_label = Label.new()
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_label.offset_left = 20.0
	_label.offset_top = 16.0
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_label)
	_say("Waiting for a command. Close this window to stop.")


func _say(text: String) -> void:
	if _label == null:
		return
	_label.text = "BOXING DEN dev agent\n" + text


func _read_cmd() -> Dictionary:
	if not FileAccess.file_exists(DIR + "/cmd.json"):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/cmd.json"))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _write(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data))
		file.close()


func _process(delta: float) -> void:
	_poll += delta
	if _poll < 0.5:
		return
	_poll = 0.0
	if not _owner:
		return
	if _pid >= 0:
		var elapsed := float(Time.get_ticks_msec() - _started_ms) / 1000.0
		if not OS.is_process_running(_pid):
			_finish(OS.get_process_exit_code(_pid), elapsed)
		elif elapsed > float(_job.get("timeout", 300)):
			OS.kill(_pid)
			_finish(-9, elapsed)
		return
	var cmd := _read_cmd()
	var id := str(cmd.get("id", ""))
	if id == "" or id == _last_id:
		return
	_last_id = id
	# Only the most recently started host acts, so two running copies never both start a job.
	var host: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/host.json")) if FileAccess.file_exists(DIR + "/host.json") else null
	if typeof(host) == TYPE_DICTIONARY and int(host.get("pid", -1)) != OS.get_process_id():
		return
	_start(cmd)


func _start(cmd: Dictionary) -> void:
	var id := str(cmd["id"])
	if not id.is_valid_identifier():
		return
	var kind := str(cmd.get("kind", ""))
	var target := str(cmd.get("target", ""))
	if kind != "import" and (not target.begins_with("res://") or target.contains("..")):
		_write(DIR + "/result_%s.json" % id, {"id": id, "exit": -1, "error": "bad target"})
		return
	var args: Array[String] = [
		"--path", ProjectSettings.globalize_path("res://"),
		"--log-file", ProjectSettings.globalize_path(DIR + "/log_%s.txt" % id),
	]
	if bool(cmd.get("headless", false)):
		args.append("--headless")
	match kind:
		"script":
			args.append_array(["-s", target])
		"scene":
			args.append(target)
		"import":
			args.append("--import")
		_:
			_write(DIR + "/result_%s.json" % id, {"id": id, "exit": -1, "error": "bad kind"})
			return
	args.append("--")
	args.append("--no-agent")
	for extra: Variant in cmd.get("args", []):
		args.append(str(extra))
	_job = cmd
	_started_ms = Time.get_ticks_msec()
	_pid = OS.create_process(OS.get_executable_path(), args)
	_say("Running %s %s (%s)" % [kind, target, id])


func _finish(exit_code: int, seconds: float) -> void:
	var id := str(_job["id"])
	_write(DIR + "/result_%s.json" % id, {"id": id, "exit": exit_code, "seconds": seconds})
	_say("Finished %s: exit %d in %.1f s. Waiting for a command." % [id, exit_code, seconds])
	_pid = -1
	_job = {}
