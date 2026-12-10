extends Node3D
## The official weigh-in, the day before the fight: a stage, a scale, the ring announcer,
## both camps and the photographers. Each boxer steps on the scale, the weight is read
## out, he flexes for the cameras; then the two of them come nose to nose for the
## face-off, and sometimes it boils over. Enter or Space skips to the fight.
## FIRST VERSION: a hall dressed with placeholder props; the boxers weigh in wearing
## their fight kit; missing weight is announced but changes nothing in the fight yet.

const FIGHT_SCENE := "res://presentation/fight.tscn"
const SCALE := Vector3(0, 0.14, 0)
const MARKS: Array[Vector3] = [Vector3(-1.5, 0, 0.9), Vector3(1.5, 0, 0.9)]
const FACE: Array[Vector3] = [Vector3(-0.36, 0, 1.0), Vector3(0.36, 0, 1.0)]
const WINGS: Array[Vector3] = [Vector3(-5.6, 0, 0.3), Vector3(5.6, 0, 0.3)]
const FIRST := 3.0            # when the first boxer starts for the scale
const SECOND := 16.5
const FACE_OFF := 30.0
const FINISH := 43.0

var _profiles: Array[FighterProfile] = []
var _rigs: Array[FighterRig] = []
var _weights: Dictionary = {}
var _time := 0.0
var _camera: Camera3D
var _flashes: Array[OmniLight3D] = []
var _flash_heat := 0.2
var _teams: Array = [[], []]
var _official: PersonRig
var _lines: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _title: Label
var _plate: PanelContainer
var _plate_name: Label
var _plate_weight: Label
var _plate_note: Label
var _caption: Label
var _fade: ColorRect
var _heated := false
var _shown_weight: Array[float] = [0.0, 0.0]
var _voice: CommentaryVoice


func _ready() -> void:
	_rng.seed = Game.fight_seed + 99
	var setup := FightSetup.create(Game.fighter_ids[0], Game.fighter_ids[1], Game.fight_seed, 3)
	for n in 2:
		_profiles.append(setup.fighters[n].profile)
	_weights = WeighIn.weigh(_profiles[0], _profiles[1], Game.fight_seed)
	Game.set_meta("weigh_in", _weights)
	_heated = _profiles[0].personality == "fiery" or _profiles[1].personality == "fiery" or Game.fight_seed % 4 == 0 or Game.has_arg("scuffle")
	var file := FileAccess.open("res://data/commentary.json", FileAccess.READ)
	if file != null:
		_lines = JSON.parse_string(file.get_as_text())
	_voice = CommentaryVoice.new()
	add_child(_voice)
	_build_hall()
	_build_people()
	_build_hud()
	Music.play("intro", -8.0)
	_cut(Vector3(0, 2.3, 8.6), Vector3(0, 1.3, 0), 44.0)


# --- the room ------------------------------------------------------------------

func _box(size: Vector3, at: Vector3, color: Color, rough: float = 0.8) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = rough
	node.material_override = material
	node.position = at
	add_child(node)
	return node


func _build_hall() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.015, 0.015, 0.02)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.5, 0.6)
	env.environment.ambient_light_energy = 0.35
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	add_child(env)
	_box(Vector3(30, 0.2, 24), Vector3(0, -0.5, 3), Color(0.05, 0.05, 0.06))            # hall floor
	_box(Vector3(12, 0.4, 5.2), Vector3(0, -0.2, 0.2), Color(0.07, 0.07, 0.085), 0.55)   # the stage
	_box(Vector3(12.2, 0.06, 0.5), Vector3(0, -0.03, 2.75), UIKit.GOLD, 0.4)               # its front edge
	_box(Vector3(12, 4.2, 0.2), Vector3(0, 1.9, -2.3), Color(0.03, 0.03, 0.04))          # backdrop wall
	# Step-and-repeat: the show's board and the sponsors, twice over.
	var boards := ["boxing_den_board", "arena_50", "boxing_den_board_alt", "gamblers_league", "boxing_den_board", "mutant_city", "boxing_den_board_alt"]
	for row in 2:
		for n in boards.size():
			RingBuilder._board(self, str(boards[(n + row * 3) % boards.size()]), Vector3(-5.1 + 1.7 * float(n), 1.05 + 1.5 * float(row), -2.18), 0.85, Vector3(0, 0, 1), false, 0.9)
	# The scale: a platform, a post and a dial head.
	_box(Vector3(0.8, 0.14, 0.7), Vector3(0, 0.07, 0), Color(0.75, 0.76, 0.8), 0.3)
	_box(Vector3(0.07, 1.5, 0.07), Vector3(0, 0.82, -0.38), Color(0.7, 0.7, 0.74), 0.3)
	_box(Vector3(0.75, 0.12, 0.1), Vector3(0, 1.6, -0.38), Color(0.12, 0.12, 0.14), 0.3)
	# The announcer's lectern.
	_box(Vector3(0.6, 1.1, 0.45), Vector3(-3.6, 0.55, 1.1), Color(0.09, 0.07, 0.05), 0.5)
	_box(Vector3(0.66, 0.04, 0.5), Vector3(-3.6, 1.12, 1.1), UIKit.GOLD, 0.4)
	# Light: a key from the front, a rim from behind, and a pool on the scale.
	for spec: Array in [[Vector3(-3, 5, 6), 2.2, 34.0], [Vector3(3, 5, 6), 2.2, 34.0], [Vector3(0, 5.5, 1.5), 3.0, 22.0]]:
		var lamp := SpotLight3D.new()
		lamp.position = spec[0]
		lamp.light_energy = float(spec[1])
		lamp.spot_range = 16.0
		lamp.spot_angle = float(spec[2])
		lamp.shadow_enabled = true
		add_child(lamp)
		lamp.look_at(Vector3((spec[0] as Vector3).x * 0.3, 1.0, 0.0))
	# Photographers' flashes come from the floor in front of the stage.
	for n in 6:
		var flash := OmniLight3D.new()
		flash.position = Vector3(-4.0 + 1.6 * float(n), 1.3, 4.6)
		flash.omni_range = 7.0
		flash.light_energy = 0.0
		flash.light_color = Color(0.9, 0.95, 1.0)
		add_child(flash)
		_flashes.append(flash)
	_camera = Camera3D.new()
	add_child(_camera)
	_camera.current = true


func _person(id: String, at: Vector3, facing: Vector3, height: float = 1.78, clip: String = "idle") -> PersonRig:
	var who := PersonRig.new()
	add_child(who)
	if not who.setup(id, height):
		who.queue_free()
		return null
	who.stand_at(at, facing, clip)
	return who


func _build_people() -> void:
	for n in 2:
		var rig := FighterRig.new()
		add_child(rig)
		rig.setup(_profiles[n])
		rig.ring_limit = 50.0
		rig.perform("stand")
		rig.snap_to(WINGS[n], Vector3(0, 0, 0.3))
		_rigs.append(rig)
		var sx := -1.0 if n == 0 else 1.0
		var camp: Array = RingsidePeople.ENTOURAGE[n]
		for member in camp.size():
			var who := _person(str(camp[member]), Vector3(sx * (3.3 + 0.75 * float(member)), 0, -1.2 + 0.25 * float(member % 2)), Vector3(-sx * 0.4, 0, 1))
			if who != null:
				(_teams[n] as Array).append(who)
	var announcer := _person("tuxedo", Vector3(-3.6, 0, 0.55), Vector3(0.5, 0, 1))
	if announcer != null:
		announcer.hold_mic = true
	_official = _person("poise_pro", Vector3(0.0, 0, -1.2), Vector3(0, 0, 1), 1.72)
	_person("woman_arms_a", Vector3(1.1, 0, -1.5), Vector3(0, 0, 1), 1.68)
	# The press, on the floor with their backs to us.
	for spec: Array in [["photog_crouch", -2.4, 1.25], ["photog_focus", -0.8, 1.75], ["photog_motion", 0.9, 1.75], ["photog_duo", 2.6, 1.78]]:
		RingBuilder._prop(self, str(spec[0]), Vector3(float(spec[1]), -0.4, 4.3), float(spec[2]), Vector3(0, 0, -1))
	var fans := ["man_t", "woman_t", "pro_t", "studio_t", "man_tank", "elegant_t", "poised", "man_blue_tee"]
	for n in fans.size():
		_person(str(fans[n]), Vector3(-5.6 + 1.6 * float(n), -0.4, 5.6 + 0.5 * float(n % 2)), Vector3(0, 0, -1), 1.7 + 0.03 * float(n % 3), "clap" if n % 3 == 0 else "idle")


# --- what the viewer reads -------------------------------------------------------

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	_title = UIKit.label("OFFICIAL WEIGH-IN", 92, UIKit.GOLD_HI, "display")
	_title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_title.offset_top = 70.0
	root.add_child(_title)
	var division: Dictionary = _weights["division"]
	var under := UIKit.label("%s  v  %s     %s%s" % [_profiles[0].last_name.to_upper(), _profiles[1].last_name.to_upper(), str(division["name"]).to_upper(),
		"" if float(division["limit"]) <= 0.0 else "   LIMIT %d LB" % int(division["limit"])], 34, Color.WHITE, "display")
	under.set_anchors_preset(Control.PRESET_CENTER_TOP)
	under.grow_horizontal = Control.GROW_DIRECTION_BOTH
	under.offset_top = 178.0
	root.add_child(under)
	_title.set_meta("under", under)
	_plate = UIKit.panel(Color(0.03, 0.02, 0.02, 0.9), UIKit.GOLD, 2, 26)
	_plate.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_plate.offset_left = 80.0
	_plate.offset_bottom = -90.0
	_plate.visible = false
	root.add_child(_plate)
	var column := VBoxContainer.new()
	_plate.add_child(column)
	_plate_name = UIKit.label("", 40, Color.WHITE, "display")
	_plate_weight = UIKit.label("", 84, UIKit.GOLD_HI, "display")
	_plate_note = UIKit.label("", 28, Color.WHITE, "display")
	for item: Label in [_plate_name, _plate_weight, _plate_note]:
		column.add_child(item)
	_caption = UIKit.label("", 34, UIKit.GOLD_HI, "display")
	_caption.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_caption.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_caption.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_caption.offset_bottom = -40.0
	_caption.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_caption.add_theme_constant_override("shadow_outline_size", 10)
	root.add_child(_caption)
	var hint := UIKit.label("ENTER  skip to the fight", 20, Color(1, 1, 1, 0.5))
	hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint.offset_right = -30.0
	hint.offset_bottom = -20.0
	root.add_child(hint)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fade)


func _say(key: String, values: Dictionary = {}) -> void:
	var options: Array = _lines.get(key, [])
	if options.is_empty():
		return
	var line := str(options[_rng.randi() % options.size()]).format(values)
	var text := line.substr(2) if line.begins_with("R|") or line.begins_with("A|") else line
	_caption.text = text
	_caption.set_meta("until", _time + 6.0)
	AudioEvents.commentary("commentary." + key, text)


func _cut(eye: Vector3, look: Vector3, fov: float) -> void:
	if _camera == null:
		return
	_camera.position = eye
	_camera.fov = fov
	_camera.look_at(look)


# --- the running order -----------------------------------------------------------

## Walks a boxer toward a point; true once he is there.
func _walk(n: int, to: Vector3, facing: Vector3, delta: float, speed: float = 1.25) -> bool:
	var rig := _rigs[n]
	var gap := to - rig.target_pos
	if gap.length() > 0.06:
		if rig._show_clip != "walk":
			rig.perform("walk")
		var step := gap.limit_length(speed * delta)
		rig.snap_to(rig.target_pos + step, rig.target_pos + step * 40.0)
		return false
	if rig._show_clip == "walk":
		rig.perform("stand")
	rig.snap_to(to, to + facing)
	return true


func _at(before: float, moment: float) -> bool:
	return before < moment and _time >= moment


## One boxer's turn on the scale, `t` seconds after he sets off.
func _turn(n: int, t: float, before: float, delta: float) -> void:
	var reading: Dictionary = _weights["readings"][n]
	var who := _profiles[n]
	var start := FIRST if n == 0 else SECOND
	var values := {"full": who.first_name + " " + who.last_name, "nick": who.nickname}
	if _at(before, start):
		_say("weigh_call", values)
		_cut(Vector3(0.6 if n == 0 else -0.6, 1.9, 6.6), Vector3(0, 1.25, 0), 40.0)
		_plate.visible = false
	if t < 5.0:
		_walk(n, SCALE, Vector3(0, 0, 1), delta)
	elif t < 11.0:
		_rigs[n].snap_to(SCALE, SCALE + Vector3(0, 0, 1))
		if _at(before, start + 5.2):
			_cut(Vector3(1.5 if n == 0 else -1.5, 1.5, 3.4), Vector3(0, 1.15, 0), 36.0)
			_plate.visible = true
			_plate_name.text = values["full"].to_upper()
			_plate_note.text = ""
			_shown_weight[n] = 0.0
		# The reading swings up and settles, the way a beam scale does.
		var settle := clampf((t - 5.2) / 2.2, 0.0, 1.0)
		_shown_weight[n] = float(reading["pounds"]) * (1.0 - pow(1.0 - settle, 3.0)) + sin(settle * 14.0) * (1.0 - settle) * 4.0
		_plate_weight.text = WeighIn.pounds_text(float(reading["pounds"]) if settle >= 1.0 else snappedf(_shown_weight[n], 0.25))
		if _at(before, start + 7.6):
			_flash_heat = 1.0
			if bool(reading["made"]):
				_plate_note.text = "MADE WEIGHT"
				_say("weigh_made", values)
				_rigs[n].mode = FighterRig.Mode.CELEBRATE           # the flex for the cameras
			else:
				_plate_note.text = "OVER BY %s" % WeighIn.pounds_text(float(reading["over"])).trim_suffix(" LB").strip_edges() + " LB"
				_plate_note.add_theme_color_override("font_color", Color(1.0, 0.3, 0.25))
				_say("weigh_missed", values)
				_rigs[n].mode = FighterRig.Mode.DEJECTED
	else:
		if _at(before, start + 11.0):
			_rigs[n].perform("walk")
			_cut(Vector3(0, 2.1, 7.6), Vector3(0, 1.25, 0.3), 42.0)
		_walk(n, MARKS[n], Vector3(-signf(MARKS[n].x), 0, 0.6), delta)


func _process(delta: float) -> void:
	var before := _time
	_time += delta
	_fade.color.a = clampf(1.0 - _time / 1.2, 0.0, 1.0) if _time < FINISH - 1.5 else clampf((_time - (FINISH - 1.5)) / 1.5, 0.0, 1.0)
	if _caption.has_meta("until") and _time > float(_caption.get_meta("until")):
		_caption.text = ""
	if _at(before, 0.8):
		_say("weigh_open")
	if _at(before, FIRST):
		_title.visible = false
		(_title.get_meta("under") as Label).visible = false
	if _time >= FIRST and _time < SECOND:
		_turn(0, _time - FIRST, before, delta)
	elif _time >= SECOND and _time < FACE_OFF:
		_turn(1, _time - SECOND, before, delta)
	elif _time >= FACE_OFF:
		_face_off(_time - FACE_OFF, before, delta)
	# Flashes: a steady trickle, a storm when something happens.
	_flash_heat = maxf(0.15, _flash_heat - delta * 0.25)
	for flash in _flashes:
		flash.light_energy = maxf(0.0, flash.light_energy - delta * 60.0)
		if randf() < delta * 5.0 * _flash_heat:
			flash.light_energy = 2.6
	if _time >= FINISH or (_time > 1.0 and Input.is_action_just_pressed("ui_accept")):
		set_process(false)
		Game.goto(FIGHT_SCENE)


func _face_off(t: float, before: float, delta: float) -> void:
	if _at(before, FACE_OFF):
		_plate.visible = false
		_say("weigh_faceoff")
		_cut(Vector3(0, 1.75, 6.2), Vector3(0, 1.3, 0.6), 38.0)
	var together := true
	for n in 2:
		if t < 6.5 or not _heated:
			together = _walk(n, FACE[n], Vector3(-signf(FACE[n].x), 0, 0), delta, 1.0) and together
	if _at(before, FACE_OFF + 3.2):
		_cut(Vector3(0, 1.5, 3.9), Vector3(0, 1.42, 1.0), 30.0)
		_flash_heat = 1.0
	if _at(before, FACE_OFF + 4.5):
		# Fists up, eye to eye.
		for rig in _rigs:
			rig.mode = FighterRig.Mode.STANCE
			rig.target_pos = rig.global_position
	if _heated:
		if _at(before, FACE_OFF + 6.5):
			# It boils over: a shove, both camps pile in, the commission gets between them.
			_say("weigh_scuffle")
			_flash_heat = 1.0
			_cut(Vector3(0.4, 1.9, 6.4), Vector3(0, 1.3, 0.8), 40.0)
			for n in 2:
				var sx := -1.0 if n == 0 else 1.0
				for member in (_teams[n] as Array).size():
					var who := (_teams[n] as Array)[member] as PersonRig
					who.walk_speed = 2.4
					who.walk_path([Vector3(sx * (1.3 + 0.6 * float(member)), 0, 0.6 + 0.4 * float(member % 2))] as Array[Vector3])
			if _official != null:
				_official.walk_speed = 2.2
				_official.walk_path([Vector3(0, 0, 0.75)] as Array[Vector3])
		if t >= 6.5:
			for n in 2:
				# pushed apart and held back
				_rigs[n].target_pos = _rigs[n].target_pos.lerp(Vector3(-0.95 if n == 0 else 0.95, 0, 1.0), 1.0 - exp(-3.0 * delta))
				for who: PersonRig in _teams[n]:
					if not who.is_walking():
						who.stand_at(who._pos, Vector3(-signf(who._pos.x), 0, 0.2), "rally")
