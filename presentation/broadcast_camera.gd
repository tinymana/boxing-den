class_name BroadcastCamera
extends Camera3D
## Television coverage of the fight, modelled on a real outside broadcast:
##
##   MAIN      the hard camera on a platform in the stands: side-on, long lens,
##             both boxers head to toe. The fight is mostly watched from here.
##   HIGH      the high wide of the ring and the house, for the start of a round.
##   LOW       a handheld operator on the ring apron, shooting through the ropes.
##   OVERHEAD  the lighting-rig camera looking straight down.
##   POST      a small camera high on a neutral corner.
##   CLOSE     a long-lens single of one boxer's head and shoulders.
##   DOWN      the apron operator on a boxer who has been knocked down.
##
## A simple director cuts between them from what is happening. The player can
## take a camera by hand (select) and hand it back (director = true).
## Presentation only: it watches the rigs and never touches the simulation.

enum Shot { MAIN, HIGH, LOW, OVERHEAD, POST, CLOSE, DOWN, CORNER, FIXED, ORBIT }

const NAMES := {Shot.MAIN: "MAIN", Shot.HIGH: "HIGH WIDE", Shot.LOW: "RINGSIDE", Shot.OVERHEAD: "OVERHEAD", Shot.POST: "CORNER POST", Shot.CLOSE: "CLOSE-UP"}
const PICKABLE: Array[Shot] = [Shot.MAIN, Shot.LOW, Shot.HIGH, Shot.OVERHEAD, Shot.POST, Shot.CLOSE]
const LIVE: Array[Shot] = [Shot.MAIN, Shot.HIGH, Shot.LOW, Shot.OVERHEAD, Shot.POST, Shot.CLOSE]
## Long-lens positions in the stands, one per side of the ring.
const PLATFORMS: Array[Vector3] = [Vector3(0, 2.9, 12.0), Vector3(-4.5, 2.9, -12.0), Vector3(12.0, 2.9, 0), Vector3(-12.0, 2.9, 0)]

var subjects: Array[FighterRig] = []
var shot: Shot = Shot.MAIN
## True: the director picks the shots. False: the camera stays where it was put.
var director := true
var rope_at := 3.05
var ringside_radius := 5.4      # developer orbit view only

var _shot_time := 0.0
var _hold := 8.0
var _heat := 0.0                # how much punching there has been lately
var _wants_close := -1          # boxer who just took a big shot
var _orbit := 0.6
var _close_on := 0
var _close_fov := 7.5
var _close_from := Vector3.ZERO
var _low_side := 1.0
var _post := Vector3.ZERO
var _look := Vector3(0, 1.2, 0)
var _fixed_pos := Vector3.ZERO
var _fixed_look := Vector3.ZERO
var _fixed_fov := 40.0
var _time := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	fov = 20.0
	near = 0.1
	far = 160.0
	var attrs := CameraAttributesPractical.new()
	attrs.dof_blur_far_enabled = true
	attrs.dof_blur_far_distance = 18.0
	attrs.dof_blur_far_transition = 10.0
	attrs.dof_blur_amount = 0.08
	attributes = attrs
	_rng.seed = 11
	_snap()


# --- Called by the fight scene ---------------------------------------------------

func cut_to(new_shot: Shot, hold_seconds: float = 0.0) -> void:
	shot = new_shot
	_shot_time = 0.0
	_hold = hold_seconds if hold_seconds > 0.0 else _rng.randf_range(7.0, 12.0)
	if shot == Shot.LOW or shot == Shot.DOWN:
		_pick_low_side()
	elif shot == Shot.POST:
		_pick_post()
	elif shot == Shot.CLOSE:
		_pick_close_platform()
	_snap()


## The player takes a camera (index into PICKABLE). Returns its name.
func select(index: int) -> String:
	director = false
	var picked: Shot = PICKABLE[clampi(index, 0, PICKABLE.size() - 1)]
	if picked == Shot.CLOSE:
		_close_on = 1 - _close_on if shot == Shot.CLOSE else _close_on
		_close_fov = 7.5
	cut_to(picked, 99999.0)
	return str(NAMES[picked])


## Start of a round: the high wide, then down to the main camera.
func establish() -> void:
	if director:
		cut_to(Shot.HIGH, 2.6)


## Every punch thrown tells the director how busy the fight is.
func note_punch(landed: bool, damage: float, defender: int) -> void:
	_heat = minf(_heat + (1.0 if landed else 0.35), 6.0)
	if landed and damage >= 8.0:
		_wants_close = defender


func knockdown(fighter: int) -> void:
	_close_on = fighter
	cut_to(Shot.DOWN, 99999.0)


func close_up(fighter: int, seconds: float, lens: float = 11.0) -> void:
	_close_on = fighter
	_close_fov = lens
	cut_to(Shot.CLOSE, seconds)


func corner_view(eye: Vector3, look_at_point: Vector3) -> void:
	_fixed_pos = eye
	_fixed_look = look_at_point
	_fixed_fov = 52.0
	cut_to(Shot.CORNER, 99999.0)


func fixed_view(eye: Vector3, look_at_point: Vector3, field_of_view: float = 38.0) -> void:
	_fixed_pos = eye
	_fixed_look = look_at_point
	_fixed_fov = field_of_view
	cut_to(Shot.FIXED, 99999.0)


# --- Where each camera stands ----------------------------------------------------

func _heads() -> Array[Vector3]:
	if subjects.size() < 2:
		return [Vector3(-0.8, 1.6, 0), Vector3(0.8, 1.6, 0)]
	return [subjects[0].head_point(), subjects[1].head_point()]


func _midpoint() -> Vector3:
	var heads := _heads()
	var mid := (heads[0] + heads[1]) * 0.5
	mid.y = 1.05
	return mid


func _spread() -> float:
	var heads := _heads()
	return Vector2(heads[0].x - heads[1].x, heads[0].z - heads[1].z).length()


## Vertical field of view that shows `width` metres across at `distance`.
func _lens_for(width: float, distance: float) -> float:
	var horizontal := atan(width * 0.5 / maxf(distance, 0.5))
	return rad_to_deg(2.0 * atan(tan(horizontal) * 9.0 / 16.0))


## A point on the apron, just outside the ropes, on the ray from `from` along `dir`.
func _apron_point(from: Vector3, dir: Vector3) -> Vector3:
	var edge := rope_at + 0.8
	var reach := 100.0
	if absf(dir.x) > 0.001:
		reach = minf(reach, (edge * signf(dir.x) - from.x) / dir.x)
	if absf(dir.z) > 0.001:
		reach = minf(reach, (edge * signf(dir.z) - from.z) / dir.z)
	var eye := from + dir * reach
	# Never from behind a corner: the post and its pad fill the frame. Slide along the
	# side of the ring until the corner is well out of the way.
	var clear := rope_at - 1.6
	if absf(eye.x) >= absf(eye.z):
		eye.z = clampf(eye.z, -clear, clear)
	else:
		eye.x = clampf(eye.x, -clear, clear)
	return eye


func _across() -> Vector3:
	var heads := _heads()
	var line := heads[1] - heads[0]
	line.y = 0.0
	return Vector3(-line.z, 0.0, line.x).normalized() if line.length() > 0.05 else Vector3(0, 0, 1)


func _pick_low_side() -> void:
	# The operator with the better distance: close, but not on top of them.
	var mid := _midpoint()
	var across := _across()
	var a := absf(_apron_point(mid, across).distance_to(mid) - 3.4)
	var b := absf(_apron_point(mid, -across).distance_to(mid) - 3.4)
	_low_side = 1.0 if a <= b else -1.0


func _pick_post() -> void:
	var mid := _midpoint()
	var best := -1.0
	for corner: Vector3 in [Vector3(rope_at, 0, -rope_at), Vector3(-rope_at, 0, rope_at)]:
		var distance := corner.distance_to(mid)
		if distance > best:
			best = distance
			_post = corner * 1.1 + Vector3(0, 2.7, 0)


func _pick_close_platform() -> void:
	# The long lens that sees his face: in front of him, a little off to one side.
	var heads := _heads()
	var who := heads[_close_on]
	var facing := heads[1 - _close_on] - who
	facing.y = 0.0
	facing = facing.normalized() if facing.length() > 0.05 else Vector3(0, 0, 1)
	var best := -9.0
	for platform in PLATFORMS:
		var to_camera := platform - who
		to_camera.y = 0.0
		var score := facing.dot(to_camera.normalized())
		if score > 0.85:
			score = 0.55      # dead ahead: the other boxer's back is in the way
		if score > best:
			best = score
			_close_from = platform


## [position, look-at point, field of view]
func _goal() -> Array:
	var mid := _midpoint()
	var spread := _spread()
	match shot:
		Shot.MAIN:
			# The operator tightens the frame when they trade and eases out when they reset.
			var eye := Vector3(mid.x * 0.3, 2.8, 12.6)
			var margin := lerpf(4.4, 2.6, clampf(_heat / 3.5, 0.0, 1.0))
			return [eye, mid + Vector3(0, 0.1, 0), clampf(_lens_for(spread + margin, eye.distance_to(mid)), 12.0, 24.0)]
		Shot.HIGH:
			return [Vector3(-9.5, 10.5, 15.0), Vector3(mid.x * 0.3, 0.2, mid.z * 0.3), 31.0]
		Shot.LOW, Shot.DOWN:
			var focus := mid
			var width := spread + 2.0
			var height := 1.2
			if shot == Shot.DOWN and subjects.size() > _close_on:
				focus = subjects[_close_on].body_point()
				width = 3.4
				height = 0.6
			var eye := _apron_point(focus, _across() * _low_side)
			eye.y = 1.2 if shot == Shot.LOW else 0.9      # between the ropes
			var shake := Vector3(sin(_time * 1.9) * 0.025, sin(_time * 2.7 + 1.0) * 0.02, 0.0)
			return [eye, Vector3(focus.x, height, focus.z) + shake, clampf(_lens_for(width, eye.distance_to(focus)), 24.0, 58.0)]
		Shot.OVERHEAD:
			return [Vector3(mid.x * 0.5, 9.0, mid.z * 0.5), Vector3(mid.x, 0.0, mid.z), 30.0]
		Shot.POST:
			return [_post, Vector3(mid.x, 1.0, mid.z), 46.0]
		Shot.CLOSE:
			var who := _heads()[_close_on]
			return [_close_from, who - Vector3(0, 0.12, 0), _close_fov]
		Shot.ORBIT:
			var radius := ringside_radius + spread * 0.4
			return [Vector3(mid.x + cos(_orbit) * radius, 2.05, mid.z + sin(_orbit) * radius), mid + Vector3(0, 0.15, 0), 40.0]
		_:
			return [_fixed_pos, _fixed_look, _fixed_fov]


func _aim() -> void:
	if position.distance_to(_look) < 0.05:
		return
	var straight_down := absf((_look - position).normalized().y) > 0.98
	look_at(_look, Vector3(0, 0, -1) if straight_down else Vector3.UP)
	var practical := attributes as CameraAttributesPractical
	if practical != null:
		practical.dof_blur_far_distance = position.distance_to(_look) + 5.0


func _snap() -> void:
	var goal := _goal()
	position = goal[0]
	_look = goal[1]
	fov = goal[2]
	_aim()


# --- The director ----------------------------------------------------------------

func _direct() -> void:
	if _shot_time < _hold:
		return
	if shot != Shot.MAIN:
		cut_to(Shot.MAIN)
		return
	if _wants_close >= 0:
		_close_on = _wants_close
		_wants_close = -1
		_close_fov = 7.5
		cut_to(Shot.CLOSE, _rng.randf_range(2.4, 3.2))
		return
	if _heat > 2.4:
		cut_to(Shot.LOW, _rng.randf_range(5.0, 8.0))
		return
	var roll := _rng.randf()
	if roll < 0.4:
		_shot_time = 0.0
		_hold = _rng.randf_range(4.0, 7.0)
	elif roll < 0.62:
		cut_to(Shot.LOW, _rng.randf_range(4.0, 6.5))
	elif roll < 0.78:
		cut_to(Shot.POST, _rng.randf_range(3.5, 5.0))
	elif roll < 0.88:
		cut_to(Shot.OVERHEAD, _rng.randf_range(3.0, 4.0))
	else:
		_close_on = _rng.randi_range(0, 1)
		_close_fov = 7.5
		cut_to(Shot.CLOSE, _rng.randf_range(2.4, 3.0))


func _process(delta: float) -> void:
	_time += delta
	_shot_time += delta
	_orbit += delta * 0.045
	_heat = maxf(0.0, _heat - delta * 0.55)
	if shot == Shot.CLOSE and _hold < 9999.0 and _shot_time >= _hold:
		cut_to(Shot.MAIN)       # timed close-ups always return, director or not
	elif director and shot in LIVE:
		_direct()
	var goal := _goal()
	var follow := 1.0 - exp(-(6.0 if shot == Shot.CLOSE else 3.5) * delta)
	position = position.lerp(goal[0], follow)
	_look = _look.lerp(goal[1], follow)
	fov = lerpf(fov, goal[2], follow)
	_aim()
