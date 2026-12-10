class_name BroadcastCamera
extends Camera3D
## Television cameras for the fight. Presentation only: it watches the rigs
## and never touches the simulation.

enum Shot { WIDE, RINGSIDE, CLOSE, CORNER, FIXED }

var subjects: Array[FighterRig] = []
var shot: Shot = Shot.WIDE
var auto_cut := true
var ringside_radius := 5.4

var _cut_timer := 8.0
var _orbit := 0.6
var _close_on := 0
var _close_time := 0.0
var _look := Vector3(0, 1.2, 0)
var _corner_pos := Vector3.ZERO
var _corner_look := Vector3.ZERO
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	fov = 38.0
	near = 0.1
	far = 120.0
	var attrs := CameraAttributesPractical.new()
	attrs.dof_blur_far_enabled = true
	attrs.dof_blur_far_distance = 11.0
	attrs.dof_blur_far_transition = 8.0
	attrs.dof_blur_amount = 0.09
	attributes = attrs
	_rng.seed = 11
	position = Vector3(0, 3.2, 8.5)


func cut_to(new_shot: Shot) -> void:
	shot = new_shot
	_snap()


func close_up(fighter: int, seconds: float) -> void:
	_close_on = fighter
	_close_time = seconds
	shot = Shot.CLOSE
	_snap()


func corner_view(eye: Vector3, look_at_point: Vector3) -> void:
	shot = Shot.CORNER
	_corner_pos = eye
	_corner_look = look_at_point
	_snap()


func fixed_view(eye: Vector3, look_at_point: Vector3, field_of_view: float = 38.0) -> void:
	shot = Shot.FIXED
	_corner_pos = eye
	_corner_look = look_at_point
	fov = field_of_view
	_snap()


func _midpoint() -> Vector3:
	if subjects.size() < 2:
		return Vector3(0, 1.2, 0)
	var mid := (subjects[0].head_point() + subjects[1].head_point()) * 0.5
	mid.y = 1.25
	return mid


func _spread() -> float:
	if subjects.size() < 2:
		return 2.0
	return subjects[0].head_point().distance_to(subjects[1].head_point())


func _goal() -> Array:
	var mid := _midpoint()
	match shot:
		Shot.WIDE:
			return [Vector3(mid.x * 0.55, 2.9, 8.2 + _spread() * 0.35), mid, 34.0]
		Shot.RINGSIDE:
			var radius := ringside_radius + _spread() * 0.4
			return [Vector3(mid.x + cos(_orbit) * radius, 2.05, mid.z + sin(_orbit) * radius), mid + Vector3(0, -0.05, 0), 40.0]
		Shot.CLOSE:
			var who := subjects[_close_on].head_point() if subjects.size() > _close_on else mid
			var from := Vector3(who.x * 0.4 + cos(_orbit) * 3.4, 1.7, who.z * 0.4 + sin(_orbit) * 3.4)
			return [from, Vector3(who.x, maxf(who.y * 0.7, 0.5), who.z), 34.0]
		_:
			return [_corner_pos, _corner_look, 52.0 if shot == Shot.CORNER else fov]


func _snap() -> void:
	var goal := _goal()
	position = goal[0]
	_look = goal[1]
	fov = goal[2]
	look_at(_look, Vector3.UP)


func _process(delta: float) -> void:
	_orbit += delta * 0.045
	if shot == Shot.CLOSE:
		_close_time -= delta
		if _close_time <= 0.0:
			cut_to(Shot.WIDE)
	elif auto_cut and (shot == Shot.WIDE or shot == Shot.RINGSIDE):
		_cut_timer -= delta
		if _cut_timer <= 0.0:
			_cut_timer = _rng.randf_range(9.0, 16.0)
			_orbit = _rng.randf_range(0.2, 2.9)
			cut_to(Shot.RINGSIDE if shot == Shot.WIDE else Shot.WIDE)
	var goal := _goal()
	var follow := 1.0 - exp(-3.5 * delta)
	position = position.lerp(goal[0], follow)
	_look = _look.lerp(goal[1], follow)
	fov = lerpf(fov, goal[2], follow)
	if position.distance_to(_look) > 0.05:
		look_at(_look, Vector3.UP)
