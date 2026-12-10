class_name FighterRig
extends Node3D
## The boxer on screen: a skinned model on the Mixamo skeleton, driven by
## motion-capture clips for stance, footwork, punches, hit reactions,
## knockdowns and the corner stool. The simulation says where he stands,
## what he throws and when it lands; this class picks the clip, times it so
## the glove arrives on the simulation's impact tick, and then corrects the
## punching arm with IK so the glove meets the other boxer's head or body.
##
## Clip names and timings live in data/animation_map.json.

enum Mode { STANCE, DOWN, SEATED, CLINCH, CELEBRATE, DEJECTED }

const MODEL_PATH := "res://assets/models/boxer_a.glb"     # first body; also carries the clip library
const BODIES_PATH := "res://data/boxer_models.json"
const CLIP_HIPS_HEIGHT := 1.05                             # hips height of the body the clips were built on
const MAP_PATH := "res://data/animation_map.json"
const MODEL_HEIGHT := 1.9
const P := "mixamorig_"
const RECOLOR_SHADER := """
shader_type spatial;
// Recolours the boxer's baked texture per fighter: skin tone, trunks and gloves.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec3 trunks_color : source_color = vec3(0.1, 0.1, 0.1);
uniform vec3 glove_color : source_color = vec3(0.6, 0.05, 0.05);
uniform vec3 skin_color : source_color = vec3(0.62, 0.4, 0.27);
void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	float luma = dot(c, vec3(0.3, 0.59, 0.11));
	float blue = smoothstep(0.06, 0.22, c.b - max(c.r, c.g));
	float red = smoothstep(0.38, 0.6, c.r - c.g) * smoothstep(0.3, 0.5, c.r);
	float skin = smoothstep(0.04, 0.16, c.r - c.b) * (1.0 - smoothstep(0.3, 0.42, c.r - c.g)) * smoothstep(0.08, 0.2, luma);
	c = mix(c, skin_color * (luma / 0.42), skin);
	c = mix(c, trunks_color * (0.3 + luma * 1.7), blue);
	c = mix(c, glove_color * (0.35 + luma * 2.2), red);
	ALBEDO = c;
	ROUGHNESS = 0.5;
	SPECULAR = 0.45;
}
"""

var profile: FighterProfile
var opponent: FighterRig
var mode: Mode = Mode.STANCE

## Where the simulation says this boxer is, and what he is facing.
var target_pos := Vector3.ZERO
var face_point := Vector3(0, 0, 1)
var hurt := false
var guarding := false
var fatigue := 0.0
var cut := [0.0, 0.0]
var bleed := [0.0, 0.0]
var swelling := [0.0, 0.0]

var _h := 1.8
var _k := 1.0
var _root := Vector3.ZERO
var _fwd := Vector3(0, 0, 1)
var _velocity := Vector3.ZERO
var _time := 0.0
var _sway := Vector3.ZERO
var _sway_vel := Vector3.ZERO
var _head_world := Vector3(0, 1.6, 0)
var _chest_world := Vector3(0, 1.3, 0)
var _head_radius := 0.12
var _body_radius := 0.2
var _rng := RandomNumberGenerator.new()

var _model: Node3D
var _skel: Skeleton3D
var _mesh: MeshInstance3D
var _player: AnimationPlayer
var _map: Dictionary = {}
var _base_clip := ""
var _punch: Dictionary = {}
var _punch_body := false
var _punch_hit := false
var _react_left := 0.0
var _down_stage := ""       # "", "fall", "down", "rise"
var _down_timer := 0.0
var _seat_drop := 0.0
var _model_height := MODEL_HEIGHT
var _floor := 0.0           # lowest point of the model's feet, in model space
var _hips_scale := 1.0      # this body's leg length relative to the clips' body
var _eyes: Array = [Vector3(0.043, 1.768, 0.1), Vector3(-0.043, 1.768, 0.1)]
static var _shared_clips: AnimationLibrary

var _rest_g: Dictionary = {}
var _head_anchor: Node3D
var _decals: Array = []
static var _decal_textures: Dictionary = {}


func setup(fighter: FighterProfile) -> void:
	profile = fighter
	_h = fighter.height_cm / 100.0
	var look: Dictionary = fighter.appearance
	var bodies: Dictionary = SimConfig.load_json(BODIES_PATH)
	var body: Dictionary = bodies.get(str(look.get("model", "")), {})
	if not body.is_empty():
		_model_height = float(body["height"])
		_floor = float(body["floor"])
		_hips_scale = float(body["hips_height"]) / CLIP_HIPS_HEIGHT
		var eyes: Dictionary = body["eyes"]
		for side in 2:
			var eye: Array = eyes["swell_L" if side == 0 else "swell_R"]
			_eyes[side] = Vector3(float(eye[0]), float(eye[2]), -float(eye[1]) + 0.03)   # Blender Z-up to Godot Y-up
	_k = _h / _model_height
	_head_radius = 0.125 * _k
	_body_radius = 0.2 * _k
	_rng.seed = hash(fighter.id)
	_map = SimConfig.load_json(MAP_PATH)

	_model = (load(str(body.get("path", MODEL_PATH))) as PackedScene).instantiate() as Node3D
	add_child(_model)
	_skel = _model.find_child("Skeleton3D", true, false) as Skeleton3D
	_mesh = _skel.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	_player = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _player == null:
		# Bodies ship without clips; they all play the one shared library.
		_player = AnimationPlayer.new()
		_model.add_child(_player)
		_player.add_animation_library("", _clip_library())
	for n in _skel.get_bone_count():
		_rest_g[_skel.get_bone_name(n)] = _skel.get_bone_global_rest(n)

	# Loops for stance, footwork and holds; everything else plays once.
	var seated: Dictionary = _map.get("seated", {})
	var knockdown: Dictionary = _map.get("knockdown", {})
	var loops: Array[String] = [str(_map.get("idle", "")), str(_map.get("victory", "")), str(seated.get("clip", "")), str(knockdown.get("down", ""))]
	for entry: Dictionary in (_map.get("move", {}) as Dictionary).values():
		loops.append(str(entry.get("clip", "")))
	for clip in loops:
		if _player.has_animation(clip):
			_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_player.playback_default_blend_time = 0.15

	# The first body is recoloured per fighter; the others wear their own painted kit.
	var source := _mesh.get_active_material(0) as BaseMaterial3D
	if body.is_empty() and source != null and source.albedo_texture != null:
		var shader := Shader.new()
		shader.code = RECOLOR_SHADER
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("albedo_tex", source.albedo_texture)
		material.set_shader_parameter("trunks_color", Color(str(look.get("trunks", "#16161a"))))
		material.set_shader_parameter("glove_color", Color(str(look.get("gloves", "#7a1515"))))
		material.set_shader_parameter("skin_color", Color(str(look.get("skin", "#9d6644"))))
		_mesh.material_override = material

	_head_anchor = Node3D.new()
	add_child(_head_anchor)
	_build_decals()
	var modifier := RigModifier.new()
	modifier.rig = self
	_skel.add_child(modifier)
	_play_base(str(_map.get("idle", "")), 0.0)
	_apply_damage_visuals()


## The clip library of the first body, with everything that would force that
## body's proportions onto another skeleton removed (bone offsets and scales).
static func _clip_library() -> AnimationLibrary:
	if _shared_clips != null:
		return _shared_clips
	var source := (load(MODEL_PATH) as PackedScene).instantiate()
	var player := source.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_shared_clips = AnimationLibrary.new()
	for clip_name in player.get_animation_list():
		var clip := player.get_animation(clip_name).duplicate(true) as Animation
		for track in range(clip.get_track_count() - 1, -1, -1):
			var kind := clip.track_get_type(track)
			var is_hips := str(clip.track_get_path(track)).ends_with(P + "Hips")
			if kind == Animation.TYPE_SCALE_3D or (kind == Animation.TYPE_POSITION_3D and not is_hips):
				clip.remove_track(track)
		_shared_clips.add_animation(clip_name, clip)
	source.free()
	return _shared_clips


func head_point() -> Vector3:
	return _head_world


func body_point() -> Vector3:
	return _chest_world - Vector3(0, 0.12 * _k, 0)


func snap_to(pos: Vector3, look_at_point: Vector3) -> void:
	target_pos = pos
	face_point = look_at_point
	_root = pos
	_velocity = Vector3.ZERO
	var flat := look_at_point - pos
	flat.y = 0.0
	if flat.length() > 0.01:
		_fwd = flat.normalized()
	_sway = Vector3.ZERO
	_sway_vel = Vector3.ZERO
	_place_model()


## punch_id: key in balance.json "punches"; windup_seconds: time until the
## simulation resolves the punch.
func start_punch(punch_id: String, punch: Dictionary, windup_seconds: float) -> void:
	if mode != Mode.STANCE:
		return
	var segment: Dictionary = (_map.get("punches", {}) as Dictionary).get(punch_id, {})
	var clip := str(segment.get("clip", ""))
	if clip == "" or not _player.has_animation(clip):
		return
	_punch = segment
	_punch_body = str(punch.get("target", "head")) == "body"
	_punch_hit = false
	_react_left = 0.0
	var start := float(segment["start"])
	var lead_in := maxf(float(segment["impact"]) - start, 0.05)
	_player.play(clip, 0.07)
	_player.seek(start, true)
	_player.speed_scale = clampf(lead_in / maxf(windup_seconds, 0.06), 0.6, 2.4)
	_base_clip = ""


## Reaction to a punch thrown at this boxer.
func react(result: String, side: int, damage: float, is_body: bool) -> void:
	var from_side := 1.0 if side == 0 else -1.0   # side 0 = hit on our left
	match result:
		"landed":
			var force := clampf(damage / 9.0, 0.25, 1.6)
			if is_body:
				_sway_vel += Vector3(0.0, -0.6, -0.5) * force
			else:
				_sway_vel += Vector3(-from_side * 1.2, -0.2, -1.6) * force
			var group := "body" if is_body else "head_light"
			if is_body and damage >= 8.0:
				group = "body_big"
			elif not is_body and damage >= 8.0:
				group = "head_big"
			elif not is_body and damage >= 4.5:
				group = "head_medium"
			# A light shot does not stop a boxer who is already punching.
			if _punch.is_empty() or damage >= 6.0:
				_play_reaction(group, 0.5 + 0.03 * damage)
		"blocked":
			_sway_vel += Vector3(0.0, 0.0, -0.6)
			if _punch.is_empty():
				_play_reaction("block", 0.4)
		"slipped":
			_sway_vel += Vector3(-from_side * 3.4, -0.5, 0.0)
		"parried":
			_sway_vel += Vector3(-from_side * 1.0, 0.0, -0.3)
		"ducked":
			_sway_vel += Vector3(0.0, -3.4, 1.2)
		"weaved":
			_sway_vel += Vector3(-from_side * 2.6, -2.4, 0.6)


func _play_reaction(group: String, seconds: float) -> void:
	if mode != Mode.STANCE:
		return
	var options: Array = (_map.get("reactions", {}) as Dictionary).get(group, [])
	var available: Array[String] = []
	for clip: String in options:
		if _player.has_animation(clip):
			available.append(clip)
	if available.is_empty():
		return
	_punch = {}
	_player.speed_scale = 1.25
	_player.play(available[_rng.randi() % available.size()], 0.06)
	_react_left = seconds
	_base_clip = ""


func knock_down() -> void:
	mode = Mode.DOWN
	_punch = {}
	_react_left = 0.0
	var knockdown: Dictionary = _map.get("knockdown", {})
	_down_stage = "fall"
	_down_timer = float(knockdown.get("fall_seconds", 0.7))
	_player.speed_scale = 1.0
	_player.play(str(knockdown.get("fall", "")), 0.08)
	_base_clip = ""


func get_up() -> void:
	if mode != Mode.DOWN:
		return
	var knockdown: Dictionary = _map.get("knockdown", {})
	_down_stage = "rise"
	_player.speed_scale = 1.6
	_player.play(str(knockdown.get("rise", "")), 0.35)
	_down_timer = _player.current_animation_length / 1.6
	_base_clip = ""


func sit(stool: Vector3, look_at_point: Vector3) -> void:
	mode = Mode.SEATED
	_punch = {}
	_react_left = 0.0
	_down_stage = ""
	snap_to(stool, look_at_point)
	var seated: Dictionary = _map.get("seated", {})
	_player.speed_scale = 0.8 + 0.6 * fatigue
	_play_base(str(seated.get("clip", "")), 0.0)
	# Sink the model so his hips rest at stool height.
	var hips_index := _skel.find_bone(P + "Hips")
	_player.advance(0.0)
	_seat_drop = maxf(0.0, _skel.get_bone_global_pose(hips_index).origin.y * _hips_scale * _k - float(seated.get("seat_height", 0.5)))
	_place_model()


func stand() -> void:
	mode = Mode.STANCE
	_down_stage = ""
	_seat_drop = 0.0
	_player.speed_scale = 1.0
	_play_base(str(_map.get("idle", "")), 0.0)


func set_condition(cut_values: Array, bleed_values: Array, swelling_values: Array, tiredness: float) -> void:
	cut = cut_values
	bleed = bleed_values
	swelling = swelling_values
	fatigue = clampf(tiredness, 0.0, 1.0)
	_apply_damage_visuals()


func _process(delta: float) -> void:
	_time += delta
	var before := _root
	if mode == Mode.STANCE or mode == Mode.CLINCH:
		_root = _root.lerp(target_pos, 1.0 - exp(-14.0 * delta))
	if delta > 0.0:
		_velocity = _velocity.lerp((_root - before) / delta, 1.0 - exp(-8.0 * delta))
	var want := face_point - _root
	want.y = 0.0
	if want.length() > 0.05 and mode != Mode.DOWN:
		_fwd = _fwd.lerp(want.normalized(), 1.0 - exp(-10.0 * delta)).normalized()

	_sway_vel += (-140.0 * _sway - 17.0 * _sway_vel) * delta
	_sway += _sway_vel * delta
	_sway = _sway.limit_length(0.45)
	_place_model()

	match mode:
		Mode.STANCE, Mode.CLINCH:
			_update_stance(delta)
		Mode.CELEBRATE:
			_player.speed_scale = 1.0
			_play_base(str(_map.get("victory", "")), 0.3)
		Mode.DEJECTED:
			_player.speed_scale = 1.0
			_play_base(str(_map.get("defeat", "")), 0.3)
		Mode.DOWN:
			_update_down(delta)


func _frame() -> Transform3D:
	var left := Vector3.UP.cross(_fwd).normalized()
	return Transform3D(Basis(left, Vector3.UP, _fwd), _root)


func _place_model() -> void:
	if _model == null:
		return
	var frame := _frame()
	_model.transform = Transform3D(frame.basis.scaled(Vector3.ONE * _k), frame.origin - Vector3(0, _seat_drop + _floor * _k, 0))


func _play_base(clip: String, blend: float) -> void:
	if clip == "" or clip == _base_clip or not _player.has_animation(clip):
		return
	_base_clip = clip
	_player.play(clip, blend)


## Picks footwork or the idle stance from how the simulation is moving him,
## and hands control back after a punch or a hit reaction.
func _update_stance(delta: float) -> void:
	if _react_left > 0.0:
		_react_left -= delta
		if _react_left > 0.0 and _player.is_playing():
			return
		_react_left = 0.0
		_player.speed_scale = 1.0
	if not _punch.is_empty():
		var at := _player.current_animation_position
		if not _punch_hit and at >= float(_punch["impact"]):
			_punch_hit = true
			_player.speed_scale = 1.2
		if at >= float(_punch["end"]) or not _player.is_playing():
			_punch = {}
			_player.speed_scale = 1.0
		else:
			return
	var local := _frame().basis.inverse() * _velocity
	var moves: Dictionary = _map.get("move", {})
	var choice := ""
	var speed := 0.0
	if absf(local.z) > 0.3 and absf(local.z) >= absf(local.x):
		choice = "forward" if local.z > 0.0 else "back"
		speed = absf(local.z)
	elif absf(local.x) > 0.22:
		choice = "left" if local.x > 0.0 else "right"
		speed = absf(local.x)
	if choice == "":
		_player.speed_scale = 1.0
		_play_base(str(_map.get("idle", "")), 0.2)
		return
	var entry: Dictionary = moves.get(choice, {})
	_play_base(str(entry.get("clip", "")), 0.15)
	_player.speed_scale = clampf(speed / maxf(float(entry.get("speed", 1.0)), 0.05), 0.7, 1.7)


func _update_down(delta: float) -> void:
	var knockdown: Dictionary = _map.get("knockdown", {})
	_down_timer -= delta
	match _down_stage:
		"fall":
			if _down_timer <= 0.0:
				_down_stage = "down"
				_player.play(str(knockdown.get("down", "")), 0.45)
		"rise":
			if _down_timer <= 0.0:
				stand()


# --- Called by RigModifier after the animation has been applied ----------------

func after_animation() -> void:
	if _skel == null:
		return
	if _hips_scale != 1.0:
		# The clips move the hips for the first body's leg length; fit them to this one.
		var hips := _bone("Hips")
		_skel.set_bone_pose_position(hips, _skel.get_bone_pose_position(hips) * _hips_scale)
	if mode == Mode.STANCE:
		_apply_sway()
		_aim_punch()
	_track_points()


func _bone(short_name: String) -> int:
	return _skel.find_bone(P + short_name)


## Leans the upper body with the hit-reaction spring, and wobbles when hurt.
func _apply_sway() -> void:
	var wobble := 1.0 if hurt else 0.0
	var side_lean := _sway.x + sin(_time * 2.3) * 0.07 * wobble
	var back_lean := _sway.z
	if absf(side_lean) < 0.002 and absf(back_lean) < 0.002 and absf(_sway.y) < 0.002:
		return
	var turn := Basis(Vector3(0, 0, 1), -side_lean * 0.9) * Basis(Vector3(1, 0, 0), -back_lean * 0.9)
	var hips := _bone("Hips")
	var hips_pose := _skel.get_bone_global_pose(hips)
	hips_pose.origin.y += _sway.y * 0.5 / _k
	hips_pose.origin.x += _sway.x * 0.25 / _k
	_skel.set_bone_global_pose(hips, hips_pose)
	for part: Array in [["Spine", 0.4], ["Spine2", 0.4], ["Neck", 0.5]]:
		var index := _bone(str(part[0]))
		var pose := _skel.get_bone_global_pose(index)
		var share := Basis.IDENTITY.slerp(turn, float(part[1]))
		_skel.set_bone_global_pose(index, Transform3D(share * pose.basis, pose.origin))


## Pulls the punching glove onto the other boxer as the clip reaches impact.
func _aim_punch() -> void:
	if _punch.is_empty() or opponent == null:
		return
	var at := _player.current_animation_position
	var impact := float(_punch["impact"])
	var weight := 0.0
	if at <= impact:
		weight = smoothstep(impact - 0.22, impact, at)
	else:
		weight = 1.0 - smoothstep(impact, impact + 0.2, at)
	if weight <= 0.01:
		return
	var side := "Left" if str(_punch.get("hand", "L")) == "L" else "Right"
	var to_model := _skel.global_transform.affine_inverse()
	var aim_world := opponent.body_point() if _punch_body else opponent.head_point()
	var surface := (opponent._body_radius if _punch_body else opponent._head_radius) / _k
	var upper := _bone(side + "Arm")
	var lower := _bone(side + "ForeArm")
	var hand := _bone(side + "Hand")
	var shoulder := _skel.get_bone_global_pose(upper).origin
	var elbow_now := _skel.get_bone_global_pose(lower).origin
	var hand_now := _skel.get_bone_global_pose(hand).origin
	var target := to_model * aim_world
	var reach_dir := (target - shoulder).normalized()
	# The glove sits beyond the wrist and must stop at the surface, not the centre.
	target -= reach_dir * (surface + 0.2)
	var solved := _ik(shoulder, target, shoulder.distance_to(elbow_now), elbow_now.distance_to(hand_now), elbow_now - shoulder)
	_turn_toward(upper, elbow_now, solved[0], weight)
	var elbow_new := _skel.get_bone_global_pose(lower).origin
	var hand_after := _skel.get_bone_global_pose(hand).origin
	var forearm: Vector3 = (solved[1] as Vector3) - (solved[0] as Vector3)
	_turn_toward(lower, hand_after, elbow_new + forearm, weight)


## Rotates a bone about its own origin so that `from_point` swings toward `to_point`.
func _turn_toward(index: int, from_point: Vector3, to_point: Vector3, weight: float) -> void:
	var pose := _skel.get_bone_global_pose(index)
	var a := (from_point - pose.origin).normalized()
	var b := (to_point - pose.origin).normalized()
	if a.dot(b) > 0.99999 or a.dot(b) < -0.999:
		return
	var turn := Quaternion.IDENTITY.slerp(Quaternion(a, b), weight)
	_skel.set_bone_global_pose(index, Transform3D(Basis(turn) * pose.basis, pose.origin))


func _track_points() -> void:
	var world := _skel.global_transform
	var head_pose := _skel.get_bone_global_pose(_bone("Head"))
	var chest_pose := _skel.get_bone_global_pose(_bone("Spine2"))
	_head_world = world * (head_pose.origin + head_pose.basis.y.normalized() * 0.07)
	_chest_world = world * chest_pose.origin
	var head_rest: Transform3D = _rest_g[P + "Head"]
	_head_anchor.global_transform = world * (head_pose * head_rest.affine_inverse())


## Two-bone IK. Returns [middle joint, end point].
static func _ik(origin: Vector3, target: Vector3, upper: float, lower: float, pole: Vector3) -> Array:
	var offset := target - origin
	var raw := offset.length()
	var dir := offset / raw if raw > 0.0001 else Vector3(0, -1, 0)
	var dist := clampf(raw, absf(upper - lower) + 0.01, upper + lower - 0.002)
	var along := (upper * upper - lower * lower + dist * dist) / (2.0 * dist)
	var height := sqrt(maxf(upper * upper - along * along, 0.0))
	var bend := pole - dir * pole.dot(dir)
	bend = bend.normalized() if bend.length() > 0.0001 else Vector3.UP
	return [origin + dir * along + bend * height, origin + dir * dist]


# --- Facial damage -------------------------------------------------------------

static func _decal_texture(kind: String) -> ImageTexture:
	if _decal_textures.has(kind):
		return _decal_textures[kind]
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var u := (float(x) + 0.5) / 32.0 - 1.0
			var v := (float(y) + 0.5) / 32.0 - 1.0
			var alpha := 0.0
			var color := Color(0.45, 0.02, 0.02)
			match kind:
				"bruise":
					alpha = pow(clampf(1.0 - sqrt(u * u + v * v), 0.0, 1.0), 1.4) * 0.85
					color = Color(0.3, 0.07, 0.2)
				"cut":
					var band := absf(v + u * 0.3)
					alpha = clampf(1.0 - band / 0.16, 0.0, 1.0) * clampf((0.85 - absf(u)) * 6.0, 0.0, 1.0)
					color = Color(0.4, 0.01, 0.01)
				"blood":
					var width := 0.2 + 0.1 * sin(v * 5.0)
					alpha = clampf(1.0 - absf(u + 0.12 * sin(v * 3.0)) / width, 0.0, 1.0) * clampf((1.0 - v) * 1.5, 0.0, 1.0)
					color = Color(0.5, 0.02, 0.02)
			image.set_pixel(x, y, Color(color.r, color.g, color.b, alpha))
	var texture := ImageTexture.create_from_image(image)
	_decal_textures[kind] = texture
	return texture


func _build_decals() -> void:
	# Positions are in the model's own space (metres at model height), on the face.
	for side in 2:
		var sx := 1.0 if side == 0 else -1.0
		var group := {}
		var eye: Vector3 = _eyes[side]
		var unit := _model_height / MODEL_HEIGHT
		var specs := [
			["bruise", eye, Vector3(0.075, 0.1, 0.065) * unit],
			["cut", eye + Vector3(sx * 0.003, 0.029, 0.0) * unit, Vector3(0.05, 0.1, 0.022) * unit],
			["blood", eye + Vector3(sx * 0.009, -0.023, 0.0) * unit, Vector3(0.024, 0.1, 0.1) * unit],
		]
		for spec: Array in specs:
			var decal := Decal.new()
			decal.texture_albedo = _decal_texture(str(spec[0]))
			decal.position = spec[1]
			decal.size = spec[2]
			decal.rotation_degrees = Vector3(90, 0, 0)
			decal.visible = false
			_head_anchor.add_child(decal)
			group[spec[0]] = decal
		_decals.append(group)


func _apply_damage_visuals() -> void:
	if _mesh == null:
		return
	for side in 2:
		var swell_amount := clampf(float(swelling[side]) / 100.0, 0.0, 1.0)
		var shape := _mesh.find_blend_shape_by_name("swell_L" if side == 0 else "swell_R")
		if shape >= 0:
			_mesh.set_blend_shape_value(shape, swell_amount)
		if side < _decals.size():
			var group: Dictionary = _decals[side]
			_set_decal(group["bruise"], clampf(swell_amount * 1.3, 0.0, 1.0))
			_set_decal(group["cut"], clampf(float(cut[side]) / 40.0, 0.0, 1.0))
			_set_decal(group["blood"], clampf(float(bleed[side]) / 70.0, 0.0, 1.0))


func _set_decal(node: Variant, amount: float) -> void:
	var decal := node as Decal
	decal.visible = amount > 0.06
	decal.albedo_mix = amount
	decal.modulate = Color(1, 1, 1, amount)
