class_name PersonRig
extends Node3D
## A walking, standing or sitting person at ringside: ring-card girls, a boxer's
## entourage, officials. The bodies are the supplied T-pose people, rigged automatically
## onto the game's Mixamo skeleton (blender/build_boxers.py, "person:" jobs), so they all
## share one small set of clips: idle, walk, wave, sit, cheer.
## Presentation only.

const MODELS_PATH := "res://data/people_models.json"
const P := "mixamorig_"

var hold_mic := false            # the ring announcer: right hand up with a microphone
var _mic: MeshInstance3D
var hold_card := false           # both arms straight up, holding the round card
var walk_speed := 1.25
const CARD_HEIGHT := 0.8          # metres

var _model: Node3D
var _skel: Skeleton3D
var _player: AnimationPlayer
var _k := 1.0
var _floor := 0.0
var _hips_height := 1.0
var _pos := Vector3.ZERO
var _facing := Vector3(0, 0, 1)
var _path: Array[Vector3] = []
var _loop_path := false
var _still_clip := "idle"
var _seat_drop := 0.0
var _card: Node3D

static var _clips: AnimationLibrary
static var _clip_hips: Dictionary = {}       # clip -> hips height of the body it was made on
static var _models: Dictionary = {}


static func available() -> Array:
	if _models.is_empty():
		_models = SimConfig.load_json(MODELS_PATH)
	return _models.keys()


func setup(id: String, height: float = 1.72) -> bool:
	if _models.is_empty():
		_models = SimConfig.load_json(MODELS_PATH)
	var info: Dictionary = _models.get(id, {})
	if info.is_empty() or not ResourceLoader.exists(str(info["path"])):
		return false
	_model = (load(str(info["path"])) as PackedScene).instantiate() as Node3D
	add_child(_model)
	_skel = _model.find_child("Skeleton3D", true, false) as Skeleton3D
	_k = height / float(info["height"])
	_floor = float(info["floor"])
	_hips_height = float(info["hips_height"])
	_player = AnimationPlayer.new()
	_model.add_child(_player)
	_player.add_animation_library("", _library())
	_player.playback_default_blend_time = 0.25
	var modifier := RigModifier.new()
	modifier.rig = self
	_skel.add_child(modifier)
	_player.play("idle")
	_place()
	return true


## One shared library: the referee's everyday clips plus sitting and cheering from the boxers'.
static func _library() -> AnimationLibrary:
	if _clips != null:
		return _clips
	_clips = AnimationLibrary.new()
	var source := (load("res://assets/models/referee.glb") as PackedScene).instantiate()
	var skeleton := source.find_child("Skeleton3D", true, false) as Skeleton3D
	var source_hips := skeleton.get_bone_global_rest(skeleton.find_bone(P + "Hips")).origin.y
	var player := source.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for clip_name in player.get_animation_list():
		var clip := player.get_animation(clip_name).duplicate(true) as Animation
		for track in range(clip.get_track_count() - 1, -1, -1):
			var kind := clip.track_get_type(track)
			var is_hips := str(clip.track_get_path(track)).ends_with(P + "Hips")
			if kind == Animation.TYPE_SCALE_3D or (kind == Animation.TYPE_POSITION_3D and not is_hips):
				clip.remove_track(track)
		if clip_name in ["idle", "walk"]:
			clip.loop_mode = Animation.LOOP_LINEAR
		_clips.add_animation(clip_name, clip)
		_clip_hips[str(clip_name)] = source_hips
	source.free()
	# Crowd clips (clapping, cheering, arguing) from the supplied motion capture.
	if ResourceLoader.exists("res://assets/models/people_clips.glb"):
		var extra := (load("res://assets/models/people_clips.glb") as PackedScene).instantiate()
		var extra_skel := extra.find_child("Skeleton3D", true, false) as Skeleton3D
		var extra_hips := extra_skel.get_bone_global_rest(extra_skel.find_bone(P + "Hips")).origin.y
		var extra_player := extra.find_child("AnimationPlayer", true, false) as AnimationPlayer
		for clip_name in extra_player.get_animation_list():
			var clip := extra_player.get_animation(clip_name).duplicate(true) as Animation
			for track in range(clip.get_track_count() - 1, -1, -1):
				var kind := clip.track_get_type(track)
				var is_hips := str(clip.track_get_path(track)).ends_with(P + "Hips")
				if kind == Animation.TYPE_SCALE_3D or (kind == Animation.TYPE_POSITION_3D and not is_hips):
					clip.remove_track(track)
			clip.loop_mode = Animation.LOOP_LINEAR
			_clips.add_animation(clip_name, clip)
			_clip_hips[str(clip_name)] = extra_hips
		extra.free()
	var boxing := FighterRig._clip_library()
	for pair: Array in [["sit", "sitting_idle"], ["cheer", "victory"]]:
		if boxing.has_animation(str(pair[1])):
			var clip := boxing.get_animation(str(pair[1])).duplicate(true) as Animation
			clip.loop_mode = Animation.LOOP_LINEAR
			_clips.add_animation(str(pair[0]), clip)
			_clip_hips[str(pair[0])] = FighterRig.CLIP_HIPS_HEIGHT
	return _clips


func stand_at(at: Vector3, facing: Vector3, clip: String = "idle") -> void:
	_pos = at
	_path.clear()
	_seat_drop = 0.0
	_still_clip = clip
	if facing.length() > 0.01:
		_facing = Vector3(facing.x, 0, facing.z).normalized()
	_place()


## Sits on a chair whose seat is `seat_height` above `at`.
func sit_at(at: Vector3, facing: Vector3, seat_height: float = 0.46) -> void:
	stand_at(at, facing, "sit")
	_seat_drop = maxf(0.0, _hips_height * _k * 0.55 - seat_height)
	_place()


## Walks through the points in order; with `loop` it keeps going round.
func walk_path(points: Array[Vector3], loop: bool = false) -> void:
	_path = points.duplicate()
	_loop_path = loop


func is_walking() -> bool:
	return not _path.is_empty()


## Gives her the round card for `round_number` to hold overhead. The card is the supplied
## artwork (assets/ui/round_cards), shown at its own proportions with its transparency.
## Round 0, or a round beyond the scheduled distance, takes the card away.
func show_card(round_number: int, scheduled_rounds: int = 12) -> void:
	var path := "res://assets/ui/round_cards/round_%02d.png" % round_number
	hold_card = round_number >= 1 and round_number <= mini(scheduled_rounds, 12) and ResourceLoader.exists(path)
	if _card == null and hold_card:
		_card = Node3D.new()
		add_child(_card)
		for face: float in [1.0, -1.0]:
			var side := MeshInstance3D.new()
			side.name = "Front" if face > 0.0 else "Back"
			var quad := QuadMesh.new()
			quad.size = Vector2(CARD_HEIGHT * 256.0 / 456.0, CARD_HEIGHT)      # the artwork is 256 x 456
			side.mesh = quad
			var material := StandardMaterial3D.new()
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			material.alpha_scissor_threshold = 0.5
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.albedo_color = Color(0.92, 0.92, 0.92)
			side.material_override = material
			side.position = Vector3(0, 0, 0.004 * face)
			side.rotation = Vector3(0, 0.0 if face > 0.0 else PI, 0)       # readable from both sides, never mirrored
			_card.add_child(side)
	if _card != null:
		_card.visible = hold_card
		if hold_card:
			for side: String in ["Front", "Back"]:
				((_card.get_node(side) as MeshInstance3D).material_override as StandardMaterial3D).albedo_texture = load(path) as Texture2D


func _process(delta: float) -> void:
	if _model == null:
		return
	var moving := false
	if not _path.is_empty():
		var to := _path[0] - _pos
		to.y = 0.0
		if to.length() < 0.08:
			var reached: Vector3 = _path.pop_front()
			if _loop_path:
				_path.append(reached)
		else:
			_pos += to.normalized() * minf(walk_speed * delta, to.length())
			_pos.y = lerpf(_pos.y, _path[0].y, clampf(delta * 3.0, 0.0, 1.0))
			_facing = _facing.lerp(to.normalized(), 1.0 - exp(-6.0 * delta)).normalized()
			moving = true
	var clip := "walk" if moving else _still_clip
	_player.speed_scale = clampf(walk_speed / 1.37, 0.6, 1.5) if moving else 1.0
	if _player.current_animation != clip and _player.has_animation(clip):
		_player.play(clip)
	_place()


func _place() -> void:
	if _model == null:
		return
	var left := Vector3.UP.cross(_facing).normalized()
	_model.transform = Transform3D(Basis(left, Vector3.UP, _facing).scaled(Vector3.ONE * _k), _pos - Vector3(0, _floor * _k + _seat_drop, 0))


## Called by RigModifier after the clip has been applied.
func after_animation() -> void:
	var hips := _skel.find_bone(P + "Hips")
	var made_on := float(_clip_hips.get(str(_player.current_animation), _hips_height))
	_skel.set_bone_pose_position(hips, _skel.get_bone_pose_position(hips) * (_hips_height / made_on))
	if hold_mic:
		# Right hand up in front of the mouth, holding the microphone.
		var arm := _skel.find_bone(P + "RightArm")
		var fore := _skel.find_bone(P + "RightForeArm")
		var hand := _skel.find_bone(P + "RightHand")
		var shoulder := _skel.get_bone_global_pose(arm)
		var elbow := _skel.get_bone_global_pose(fore).origin
		_skel.set_bone_global_pose(arm, Transform3D(Basis(Quaternion((elbow - shoulder.origin).normalized(), Vector3(0.05, -0.8, 0.6).normalized())) * shoulder.basis, shoulder.origin))
		var fore_pose := _skel.get_bone_global_pose(fore)
		var wrist := _skel.get_bone_global_pose(hand).origin
		_skel.set_bone_global_pose(fore, Transform3D(Basis(Quaternion((wrist - fore_pose.origin).normalized(), Vector3(0.5, 0.8, 0.15).normalized())) * fore_pose.basis, fore_pose.origin))
		if _mic == null:
			_mic = MeshInstance3D.new()
			var stick := CylinderMesh.new()
			stick.top_radius = 0.024
			stick.bottom_radius = 0.016
			stick.height = 0.2
			_mic.mesh = stick
			var dark := StandardMaterial3D.new()
			dark.albedo_color = Color(0.05, 0.05, 0.06)
			dark.metallic = 0.6
			dark.roughness = 0.4
			_mic.material_override = dark
			var holder := BoneAttachment3D.new()
			holder.bone_name = P + "RightHand"
			_skel.add_child(holder)
			holder.add_child(_mic)
			_mic.position = Vector3(0, 0.1, 0.04)
	if hold_card:
		var hands := Vector3.ZERO
		for side: String in ["Left", "Right"]:
			var sx := 1.0 if side == "Left" else -1.0
			var arm := _skel.find_bone(P + side + "Arm")
			var fore := _skel.find_bone(P + side + "ForeArm")
			var hand := _skel.find_bone(P + side + "Hand")
			var shoulder := _skel.get_bone_global_pose(arm)
			var elbow := _skel.get_bone_global_pose(fore).origin
			var want := Vector3(sx * 0.22, 1.0, 0.1).normalized()
			var now := (elbow - shoulder.origin).normalized()
			_skel.set_bone_global_pose(arm, Transform3D(Basis(Quaternion(now, want)) * shoulder.basis, shoulder.origin))
			var fore_pose := _skel.get_bone_global_pose(fore)
			var wrist := _skel.get_bone_global_pose(hand).origin
			var fore_now := (wrist - fore_pose.origin).normalized()
			_skel.set_bone_global_pose(fore, Transform3D(Basis(Quaternion(fore_now, Vector3(sx * 0.05, 1.0, 0.0).normalized())) * fore_pose.basis, fore_pose.origin))
			hands += _skel.get_bone_global_pose(hand).origin
		if _card != null:
			_card.global_transform = Transform3D(_model.global_transform.basis.orthonormalized(), _skel.global_transform * (hands * 0.5) + Vector3(0, CARD_HEIGHT * 0.42, 0))
