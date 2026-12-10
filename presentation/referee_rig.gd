class_name RefereeRig
extends Node3D
## The referee: stays close to the action without getting between the boxers,
## steps in to count over a knockdown and to break a clinch. Presentation
## only; the simulation's referee decisions come from FightSim.
##
## The supplied model has walking and running clips but no standing or
## counting clips yet, so standing still and the count gesture are posed in code.

const MODEL_PATH := "res://assets/models/referee.glb"
const P := "mixamorig_"

var boxers: Array[FighterRig] = []
var ring_half := 2.9
## Set to the downed boxer's index during a count, else -1.
var counting_over := -1
var breaking := false

var _model: Node3D
var _skel: Skeleton3D
var _player: AnimationPlayer
var _pos := Vector3(0, 0, -2.0)
var _facing := Vector3(0, 0, 1)
var _side := 1.0
var _moving := false
var _count_pulse := 0.0
var _time := 0.0


func _ready() -> void:
	if not ResourceLoader.exists(MODEL_PATH):
		return
	_model = (load(MODEL_PATH) as PackedScene).instantiate() as Node3D
	add_child(_model)
	_skel = _model.find_child("Skeleton3D", true, false) as Skeleton3D
	_player = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _player != null:
		for clip in _player.get_animation_list():
			_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	if _skel != null:
		var modifier := RigModifier.new()
		modifier.rig = self
		_skel.add_child(modifier)


## Called on every count of the referee.
func count_beat() -> void:
	_count_pulse = 1.0


func _process(delta: float) -> void:
	if _model == null or boxers.size() < 2:
		return
	_time += delta
	_count_pulse = maxf(0.0, _count_pulse - delta * 1.6)
	var a := boxers[0].head_point()
	var b := boxers[1].head_point()
	a.y = 0.0
	b.y = 0.0
	var mid := (a + b) * 0.5
	var line := b - a
	var across := Vector3(-line.z, 0.0, line.x).normalized() if line.length() > 0.05 else Vector3(0, 0, 1)

	var goal := mid + across * _side * 1.9
	var look := mid
	if counting_over >= 0:
		var down := boxers[counting_over].head_point()
		down.y = 0.0
		var other := boxers[1 - counting_over].head_point()
		other.y = 0.0
		var away := (down - other).normalized() if down.distance_to(other) > 0.05 else across
		goal = down + across * _side * 1.0 - away * 0.2
		look = down
	elif breaking:
		goal = mid + across * _side * 0.95
	else:
		# Pick the side that keeps him inside the ropes and needs the shorter walk.
		var other_side := mid - across * _side * 1.9
		var limit := ring_half - 0.5
		var goal_out := maxf(absf(goal.x), absf(goal.z)) > limit
		var other_out := maxf(absf(other_side.x), absf(other_side.z)) > limit
		if (goal_out and not other_out) or (goal_out == other_out and _pos.distance_to(other_side) + 1.2 < _pos.distance_to(goal)):
			_side = -_side
			goal = other_side
	var limit_all := ring_half - 0.35
	goal = Vector3(clampf(goal.x, -limit_all, limit_all), 0.0, clampf(goal.z, -limit_all, limit_all))

	var to_goal := goal - _pos
	var distance := to_goal.length()
	var speed := 0.0
	if distance > 0.35 or (_moving and distance > 0.12):
		speed = clampf(distance * 2.2, 0.5, 2.4 if counting_over >= 0 or breaking else 1.5)
		_pos += to_goal.normalized() * minf(speed * delta, distance)
		_moving = true
	else:
		_moving = false
	# Never stand inside a boxer.
	for boxer in boxers:
		var p := boxer.head_point()
		p.y = 0.0
		var gap := _pos - p
		if gap.length() < 0.9 and gap.length() > 0.001 and counting_over < 0:
			_pos = p + gap.normalized() * 0.9

	var want := look - _pos
	want.y = 0.0
	if _moving and counting_over < 0 and distance > 1.2:
		want = want.normalized() * 0.5 + to_goal.normalized() * 0.5
	if want.length() > 0.05:
		_facing = _facing.lerp(want.normalized(), 1.0 - exp(-8.0 * delta)).normalized()
	var left := Vector3.UP.cross(_facing).normalized()
	_model.transform = Transform3D(Basis(left, Vector3.UP, _facing), _pos)

	if _player != null:
		if _moving:
			var clip := "Running" if speed > 1.9 and _player.has_animation("Running") else "Walking"
			if _player.current_animation != clip or not _player.is_playing():
				_player.play(clip, 0.2)
			_player.speed_scale = clampf(speed / 1.3, 0.6, 1.6)
		elif _player.is_playing():
			_player.pause()


## After the clip: when standing still, bring the arms down from the model's
## T-pose and straighten up; during a count, raise and chop the right arm.
func after_animation() -> void:
	if _skel == null:
		return
	if not _moving:
		_skel.reset_bone_poses()
		_swing_arm("Left", Vector3(0.25, -1.0, 0.12))
		if counting_over >= 0:
			var lift := _count_pulse * _count_pulse
			_swing_arm("Right", Vector3(-0.15, -0.2 + 0.9 * lift, 1.0).normalized())
		else:
			_swing_arm("Right", Vector3(-0.25, -1.0, 0.12))
		var spine := _skel.find_bone(P + "Spine")
		if spine >= 0:
			var pose := _skel.get_bone_global_pose(spine)
			var lean := 0.25 if counting_over >= 0 else 0.03 + 0.01 * sin(_time * 1.7)
			_skel.set_bone_global_pose(spine, Transform3D(Basis(Vector3(1, 0, 0), lean) * pose.basis, pose.origin))


## Points a whole arm (model space direction) by turning the upper-arm bone.
func _swing_arm(side: String, direction: Vector3) -> void:
	var upper := _skel.find_bone(P + side + "Arm")
	var lower := _skel.find_bone(P + side + "ForeArm")
	if upper < 0 or lower < 0:
		return
	var pose := _skel.get_bone_global_pose(upper)
	var now := (_skel.get_bone_global_pose(lower).origin - pose.origin).normalized()
	var want := direction.normalized()
	if now.dot(want) > 0.9999 or now.dot(want) < -0.999:
		return
	_skel.set_bone_global_pose(upper, Transform3D(Basis(Quaternion(now, want)) * pose.basis, pose.origin))
