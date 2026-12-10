class_name RefereeRig
extends Node3D
## The referee: stays close to the action without getting between the boxers,
## steps in to count over a knockdown and to break a clinch. Presentation
## only; the simulation's referee decisions come from FightSim.
##
## He is on the same Mixamo skeleton as the boxers and plays his own clips:
## standing idle, walk, the count over a downed boxer and waving a fight off.

const MODEL_PATH := "res://assets/models/referee.glb"
const P := "mixamorig_"
const ROOM := 3.0          # metres he likes to keep from the middle of the action
const SIZE := 0.96         # a touch smaller than the boxers, who fight in a crouch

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
var _waving := 0.0
var _frozen := false              # waving the fight off: he stands where he is
var _out_of_place := 0.0          # seconds his view of the fight has been bad
var _between := 0.0               # seconds left of stepping in between the boxers
## When set (a Vector3), he walks there and waits instead of following the boxers:
## the centre of the ring during introductions, beside the winner at the end.
## Where the broadcast camera is: he keeps out of its line to the boxers.
var view_from := Vector3(0, 2.8, 12.6)
var park_at: Variant = null
## World position his nearer hand goes to (raising the winner's arm), or null.
var hold_point: Variant = null
var _hold := 0.0
var _hold_at := Vector3.ZERO
## Replay (see FighterRig): where he stood and what he was doing.
var clock := 0.0
var recording := false
var _history: Array = []          # [time, model transform, clip, clip position]
var _replaying := false
var _floor := 0.019


func _ready() -> void:
	if not ResourceLoader.exists(MODEL_PATH):
		return
	_model = (load(MODEL_PATH) as PackedScene).instantiate() as Node3D
	add_child(_model)
	_skel = _model.find_child("Skeleton3D", true, false) as Skeleton3D
	_player = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for clip: String in ["idle", "walk", "count"]:
		if _player.has_animation(clip):
			_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	# Side steps, so he can shift along the ropes while still watching the fight.
	if ResourceLoader.exists("res://assets/models/people_clips.glb"):
		var extra := (load("res://assets/models/people_clips.glb") as PackedScene).instantiate()
		var extra_player := extra.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var library := _player.get_animation_library(_player.get_animation_library_list()[0])
		for clip_name: String in ["strafe_left", "strafe_right"]:
			if extra_player.has_animation(clip_name) and not library.has_animation(clip_name):
				var clip := extra_player.get_animation(clip_name).duplicate(true) as Animation
				clip.loop_mode = Animation.LOOP_LINEAR
				library.add_animation(clip_name, clip)
		extra.free()
	var modifier := RigModifier.new()
	modifier.rig = self
	_skel.add_child(modifier)
	_player.playback_default_blend_time = 0.25
	_player.play("idle")


## Runs after his clip each frame: when `hold_point` is set (the winner's wrist) his
## nearer arm goes up to it.
func after_animation() -> void:
	_hold = move_toward(_hold, 1.0 if hold_point != null else 0.0, get_process_delta_time() * 2.5)
	if _hold <= 0.01 or _skel == null:
		return
	if hold_point != null:
		_hold_at = hold_point
	var target := _skel.global_transform.affine_inverse() * _hold_at
	var side := "Left" if target.x > 0.0 else "Right"
	var upper := _skel.find_bone(P + side + "Arm")
	var lower := _skel.find_bone(P + side + "ForeArm")
	var hand := _skel.find_bone(P + side + "Hand")
	var shoulder := _skel.get_bone_global_pose(upper).origin
	var elbow_now := _skel.get_bone_global_pose(lower).origin
	var hand_now := _skel.get_bone_global_pose(hand).origin
	var solved := FighterRig._ik(shoulder, target, shoulder.distance_to(elbow_now), elbow_now.distance_to(hand_now), Vector3(signf(target.x) * 0.4, -0.3, 0.2))
	_swing(upper, elbow_now, solved[0])
	_swing(lower, _skel.get_bone_global_pose(hand).origin, _skel.get_bone_global_pose(lower).origin + ((solved[1] as Vector3) - (solved[0] as Vector3)))


func _swing(index: int, from_point: Vector3, to_point: Vector3) -> void:
	var pose := _skel.get_bone_global_pose(index)
	var a := (from_point - pose.origin).normalized()
	var b := (to_point - pose.origin).normalized()
	if absf(a.dot(b)) > 0.9999:
		return
	_skel.set_bone_global_pose(index, Transform3D(Basis(Quaternion.IDENTITY.slerp(Quaternion(a, b), _hold)) * pose.basis, pose.origin))


func show_replay(time: float) -> void:
	if _history.is_empty() or _model == null:
		return
	var index := 0
	while index < _history.size() - 1 and float(_history[index + 1][0]) < time:
		index += 1
	var frame: Array = _history[index]
	_replaying = true
	_model.transform = frame[1]
	if str(frame[2]) != "" and _player.has_animation(str(frame[2])):
		_player.play(str(frame[2]), 0.0)
		_player.seek(float(frame[3]), true)
		_player.pause()


func end_replay() -> void:
	if _replaying:
		_replaying = false
		_player.play("idle")


## Called on every count of the referee.
func count_beat() -> void:
	pass


## Breaking a clinch: a sharp one-arm signal as he steps them apart.
func break_signal() -> void:
	if _player == null or not _player.has_animation("wave_2") or _waving > 0.0:
		return
	_waving = 1.1
	_frozen = false
	_between = 1.3
	_player.speed_scale = 1.5
	_player.play("wave_2", 0.15)
	_player.seek(0.3, true)


## Waves the fight off: arms crossed overhead.
func wave_off() -> void:
	if _player == null or not _player.has_animation("wave"):
		return
	counting_over = -1
	_waving = _player.get_animation("wave").length
	_frozen = true
	_player.speed_scale = 1.0
	_player.play("wave", 0.2)


func _process(delta: float) -> void:
	if _model == null or boxers.size() < 2 or _replaying:
		return
	if recording:
		_history.append([clock, _model.transform, _player.current_animation, _player.current_animation_position if _player.current_animation != "" else 0.0])
		while float(_history[0][0]) < clock - FighterRig.HISTORY_SECONDS:
			_history.pop_front()
	_between = maxf(0.0, _between - delta)
	if _waving > 0.0:
		_waving -= delta
		if _frozen:
			return
	var a := boxers[0].head_point()
	var b := boxers[1].head_point()
	a.y = 0.0
	b.y = 0.0
	var mid := (a + b) * 0.5
	var line := b - a
	var across := Vector3(-line.z, 0.0, line.x).normalized() if line.length() > 0.05 else Vector3(0, 0, 1)

	var goal := mid + across * _side * ROOM
	var look := mid
	if park_at != null:
		goal = park_at
		look = (park_at as Vector3) + Vector3(0, 0, 4)
	elif counting_over >= 0:
		var down := boxers[counting_over].head_point()
		down.y = 0.0
		var other := boxers[1 - counting_over].head_point()
		other.y = 0.0
		var away := (down - other).normalized() if down.distance_to(other) > 0.05 else across
		goal = down + across * _side * 1.0 - away * 0.2
		look = down
	elif _between > 0.0:
		goal = mid + across * _side * 0.15      # in between them, parting them
	elif breaking:
		goal = mid + across * _side * 0.8
	else:
		# Where to stand: try places all round the two boxers at his working distance and
		# take the best one inside the ropes: side-on to them, clear of both, not far to walk.
		var limit := ring_half - 0.45
		var along := line.normalized() if line.length() > 0.05 else Vector3(1, 0, 0)
		var best_score := -1e9
		for angle: float in [90.0, -90.0, 65.0, -65.0, 115.0, -115.0, 40.0, -40.0, 140.0, -140.0]:
			var spot := mid + along.rotated(Vector3.UP, deg_to_rad(angle)) * ROOM
			var over := maxf(maxf(absf(spot.x), absf(spot.z)) - limit, 0.0)
			spot = Vector3(clampf(spot.x, -limit, limit), 0.0, clampf(spot.z, -limit, limit))
			var room := minf(spot.distance_to(a), spot.distance_to(b))
			var score := -absf(absf(angle) - 90.0) * 0.012 - over * 2.5 - _pos.distance_to(spot) * 0.22 + minf(room, ROOM - 0.6) * 1.2
			# Never between the camera and the fight: a referee works the far side of the action.
			var toward_camera := Vector3(view_from.x - mid.x, 0.0, view_from.z - mid.z).normalized()
			score -= maxf(0.0, (spot - mid).normalized().dot(toward_camera) + 0.15) * 3.0
			if score > best_score:
				best_score = score
				goal = spot
	var limit_all := ring_half - 0.35
	goal = Vector3(clampf(goal.x, -limit_all, limit_all), 0.0, clampf(goal.z, -limit_all, limit_all))

	# A real referee plants himself where he can see both men and only moves when the
	# action has left him behind: too close, too far, or looking at one boxer's back.
	var urgent := park_at != null or counting_over >= 0 or _between > 0.0 or breaking
	if not urgent and not _moving:
		var from_mid := _pos - mid
		var range_now := from_mid.length()
		var side_on := absf(from_mid.normalized().dot(line.normalized())) if line.length() > 0.05 and range_now > 0.05 else 0.0
		var nearest := minf(_pos.distance_to(a), _pos.distance_to(b))
		var blocking := from_mid.normalized().dot(Vector3(view_from.x - mid.x, 0.0, view_from.z - mid.z).normalized()) > 0.35
		var good := nearest > 2.0 and range_now < ROOM + 1.3 and side_on < 0.8 and not blocking
		_out_of_place = 0.0 if good else _out_of_place + delta
		if _out_of_place < 0.7:
			goal = _pos                   # happy where he is: stand and watch
	var to_goal := goal - _pos
	var distance := to_goal.length()
	var speed := 0.0
	if distance > 0.35 or (_moving and distance > 0.15):
		speed = clampf(distance * 2.2, 0.5, 2.4 if counting_over >= 0 or breaking else 1.3)
		_pos += to_goal.normalized() * minf(speed * delta, distance)
		_moving = true
	else:
		if _moving:
			_out_of_place = 0.0
		_moving = false
	# Never stand inside a boxer.
	for boxer in boxers:
		var p := boxer.head_point()
		p.y = 0.0
		var gap := _pos - p
		var keep := 0.5 if _between > 0.0 else 0.9       # a hard minimum only; his working distance comes from where he chooses to stand
		if gap.length() < keep and gap.length() > 0.001 and counting_over < 0 and park_at == null:      # told where to stand: he stands there
			_pos = p + gap.normalized() * keep

	# Whatever happens, he is inside the ropes.
	var inside := ring_half - 0.3
	_pos = Vector3(clampf(_pos.x, -inside, inside), 0.0, clampf(_pos.z, -inside, inside))

	var want := look - _pos
	want.y = 0.0
	if _moving and counting_over < 0 and distance > 2.2:
		want = want.normalized() * 0.5 + to_goal.normalized() * 0.5
	if want.length() > 0.05:
		_facing = _facing.lerp(want.normalized(), 1.0 - exp(-8.0 * delta)).normalized()
	var left := Vector3.UP.cross(_facing).normalized()
	_model.transform = Transform3D(Basis(left, Vector3.UP, _facing).scaled(Vector3.ONE * SIZE), _pos + Vector3(0, _floor * SIZE, 0))

	var clip := "idle"
	_player.speed_scale = 1.0
	if _moving:
		clip = "walk"
		_player.speed_scale = clampf(speed / 1.37, 0.6, 1.7)
		# A short shift across his own front: side-step, eyes still on the boxers.
		var sideways := to_goal.normalized().dot(left)
		if absf(sideways) > 0.75 and distance < 2.2 and counting_over < 0 and _player.has_animation("strafe_left"):
			clip = "strafe_left" if sideways > 0.0 else "strafe_right"
			_player.speed_scale = clampf(speed / 0.51, 0.7, 2.0)
	elif counting_over >= 0:
		clip = "count"
	if _player.current_animation != clip:
		_player.play(clip)
