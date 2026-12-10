class_name FighterRig
extends Node3D
## PLACEHOLDER boxer built from primitive shapes and animated in code.
## It exists so the simulation can be watched before real characters and
## animation clips arrive from Blender. It is not a production asset.
##
## The rig is driven by a few targets (where to stand, who to face, where each
## glove should be) and solves arms and legs with two-bone IK, so punches
## reach the opponent and feet step under the body.

enum Mode { STANCE, DOWN, SEATED, CLINCH, CELEBRATE, DEJECTED }

var profile: FighterProfile
var opponent: FighterRig
var mode: Mode = Mode.STANCE

## Where the simulation says this boxer is, and what he is facing.
var target_pos := Vector3.ZERO
var face_point := Vector3(0, 0, 1)
var hurt := false
var guarding := false
var fatigue := 0.0            # 0 fresh .. 1 exhausted
var cut := [0.0, 0.0]
var bleed := [0.0, 0.0]
var swelling := [0.0, 0.0]

var _h := 1.8
var _mirror := 1.0            # +1 orthodox, -1 southpaw
var _root := Vector3.ZERO
var _fwd := Vector3(0, 0, 1)
var _time := 0.0
var _parts: Dictionary = {}
var _head: Node3D
var _damage_nodes: Array = []

# Punch in progress.
var _punch_arm := -1
var _punch_t := 0.0
var _punch_windup := 0.2
var _punch_recover := 0.25
var _punch_arc := "straight"
var _punch_body := false

# Upper-body sway spring (local x = sideways, y = dip, z = forward/back).
var _sway := Vector3.ZERO
var _sway_vel := Vector3.ZERO
var _down_t := 0.0

# Foot planting.
var _planted := [Vector3.ZERO, Vector3.ZERO]
var _step_foot := -1
var _step_t := 0.0
var _step_from := Vector3.ZERO
var _step_to := Vector3.ZERO
var _feet_ready := false

var _head_world := Vector3(0, 1.6, 0)
var _chest_world := Vector3(0, 1.3, 0)


func setup(fighter: FighterProfile) -> void:
	profile = fighter
	_h = fighter.height_cm / 100.0
	_mirror = 1.0 if fighter.stance == "orthodox" else -1.0
	var look: Dictionary = fighter.appearance
	var skin := _material(Color(str(look.get("skin", "#b07a55"))), 0.42, true)
	var trunks := _material(Color(str(look.get("trunks", "#222222"))), 0.7)
	var trim := _material(Color(str(look.get("trim", "#c9a24a"))), 0.6)
	var gloves := _material(Color(str(look.get("gloves", "#7a1515"))), 0.32)
	var boots := _material(Color("#141414"), 0.5)
	var hair := _material(Color("#17110d"), 0.9)

	var s := _h / 1.8
	_capsule("waist", 0.125 * s, 0.30 * _h, skin)
	_ellipsoid("chest", Vector3(0.2, 0.2, 0.135) * s, skin)
	_ellipsoid("pelvis", Vector3(0.165, 0.13, 0.135) * s, trunks)
	_ellipsoid("band", Vector3(0.158, 0.035, 0.13) * s, trim)
	_capsule("neck", 0.052 * s, 0.06 * _h, skin)
	for side in 2:
		var tag := "l" if side == 0 else "r"
		_ellipsoid("shoulder_" + tag, Vector3(0.078, 0.078, 0.078) * s, skin)
		_capsule("upper_" + tag, 0.052 * s, 0.165 * _h, skin)
		_capsule("fore_" + tag, 0.044 * s, 0.15 * _h, skin)
		_ellipsoid("glove_" + tag, Vector3(0.082, 0.082, 0.105) * s, gloves)
		_capsule("thigh_" + tag, 0.075 * s, 0.245 * _h, skin)
		_capsule("short_" + tag, 0.088 * s, 0.11 * _h, trunks)
		_capsule("shin_" + tag, 0.052 * s, 0.245 * _h, skin)
		_ellipsoid("boot_" + tag, Vector3(0.055, 0.05, 0.125) * s, boots)

	_head = Node3D.new()
	add_child(_head)
	_head_piece(Vector3.ZERO, Vector3(0.097, 0.114, 0.105) * s, skin)
	_head_piece(Vector3(0, 0.04, -0.022) * s, Vector3(0.099, 0.095, 0.1) * s, hair)
	_head_piece(Vector3(0, -0.008, 0.1) * s, Vector3(0.016, 0.02, 0.018) * s, skin)
	var eye := _material(Color("#0d0a08"), 0.2)
	var bruise := _material(Color("#6b2a3a"), 0.5)
	var blood := _material(Color("#a80f0f"), 0.25)
	for side in 2:
		var sx := 1.0 if side == 0 else -1.0
		_head_piece(Vector3(sx * 0.036, 0.022, 0.09) * s, Vector3(0.013, 0.009, 0.01) * s, eye)
		var swell := _head_piece(Vector3(sx * 0.04, 0.024, 0.086) * s, Vector3.ONE * 0.012 * s, bruise)
		var gash := _head_piece(Vector3(sx * 0.04, 0.05, 0.094) * s, Vector3(0.02, 0.004, 0.006) * s, blood)
		var streak := _head_piece(Vector3(sx * 0.046, 0.02, 0.092) * s, Vector3(0.005, 0.03, 0.005) * s, blood)
		_damage_nodes.append({"swell": swell, "gash": gash, "streak": streak, "sx": sx, "scale": s})
	_apply_damage_visuals()


func head_point() -> Vector3:
	return _head_world


func body_point() -> Vector3:
	return _chest_world - Vector3(0, 0.2 * _h / 1.8, 0)


func snap_to(pos: Vector3, look_at_point: Vector3) -> void:
	target_pos = pos
	face_point = look_at_point
	_root = pos
	var flat := look_at_point - pos
	flat.y = 0.0
	if flat.length() > 0.01:
		_fwd = flat.normalized()
	_feet_ready = false
	_sway = Vector3.ZERO
	_sway_vel = Vector3.ZERO


## punch: a punch definition from balance.json.
func start_punch(punch: Dictionary, windup_seconds: float, recover_seconds: float) -> void:
	var is_lead := str(punch.get("hand", "lead")) == "lead"
	_punch_arm = (0 if is_lead else 1) if _mirror > 0.0 else (1 if is_lead else 0)
	_punch_t = 0.0
	_punch_windup = maxf(windup_seconds, 0.08)
	_punch_recover = maxf(recover_seconds, 0.12)
	_punch_arc = str(punch.get("arc", "straight"))
	_punch_body = str(punch.get("target", "head")) == "body"


## Reaction to a punch thrown at this boxer.
func react(result: String, side: int, damage: float, is_body: bool) -> void:
	var from_side := 1.0 if side == 0 else -1.0   # side 0 = hit on our left
	match result:
		"landed":
			var force := clampf(damage / 9.0, 0.25, 1.6)
			if is_body:
				_sway_vel += Vector3(0.0, -1.2, -0.6) * force
			else:
				_sway_vel += Vector3(-from_side * 1.6, -0.3, -2.4) * force
		"blocked":
			_sway_vel += Vector3(0.0, 0.0, -0.8)
		"slipped":
			_sway_vel += Vector3(-from_side * 3.2, -0.4, 0.0)
		"parried":
			_sway_vel += Vector3(-from_side * 1.0, 0.0, -0.3)
		"ducked":
			_sway_vel += Vector3(0.0, -3.6, 0.6)
		"weaved":
			_sway_vel += Vector3(-from_side * 2.4, -2.6, 0.4)


func knock_down() -> void:
	mode = Mode.DOWN
	_punch_arm = -1


func get_up() -> void:
	mode = Mode.STANCE


func sit(stool: Vector3, look_at_point: Vector3) -> void:
	mode = Mode.SEATED
	_punch_arm = -1
	_down_t = 0.0
	snap_to(stool, look_at_point)


func stand() -> void:
	mode = Mode.STANCE
	_feet_ready = false


func set_condition(cut_values: Array, bleed_values: Array, swelling_values: Array, tiredness: float) -> void:
	cut = cut_values
	bleed = bleed_values
	swelling = swelling_values
	fatigue = clampf(tiredness, 0.0, 1.0)
	_apply_damage_visuals()


func _process(delta: float) -> void:
	_time += delta
	# Follow the simulation.
	var follow := 1.0 - exp(-14.0 * delta)
	if mode == Mode.STANCE or mode == Mode.CLINCH:
		_root = _root.lerp(target_pos, follow)
	var want := face_point - _root
	want.y = 0.0
	if want.length() > 0.05 and mode != Mode.DOWN:
		_fwd = _fwd.lerp(want.normalized(), 1.0 - exp(-10.0 * delta)).normalized()

	# Sway spring.
	_sway_vel += (-140.0 * _sway - 17.0 * _sway_vel) * delta
	_sway += _sway_vel * delta
	_sway = _sway.limit_length(0.45)

	var down_goal := 1.0 if mode == Mode.DOWN else 0.0
	var down_speed := 2.4 if down_goal > _down_t else 0.9
	_down_t = move_toward(_down_t, down_goal, down_speed * delta)

	if _punch_arm >= 0:
		_punch_t += delta
		if _punch_t > _punch_windup + 0.05 + _punch_recover:
			_punch_arm = -1

	_solve(delta)


func _punch_envelope() -> float:
	if _punch_arm < 0:
		return 0.0
	if _punch_t < _punch_windup:
		var t := _punch_t / _punch_windup
		return t * t * (3.0 - 2.0 * t)
	if _punch_t < _punch_windup + 0.05:
		return 1.0
	var back := (_punch_t - _punch_windup - 0.05) / _punch_recover
	return 1.0 - clampf(back, 0.0, 1.0)


func _solve(delta: float) -> void:
	var s := _h / 1.8
	var left := Vector3.UP.cross(_fwd).normalized()
	var frame := Transform3D(Basis(left, Vector3.UP, _fwd), _root)
	var inverse := frame.affine_inverse()
	var env := _punch_envelope()
	var seated := mode == Mode.SEATED
	var wobble := 0.0
	if hurt and mode == Mode.STANCE:
		wobble = 1.0

	# --- Hips and spine (local space) ---
	var bob := sin(_time * 2.4 + float(get_instance_id() % 7)) * (0.01 + 0.012 * fatigue)
	var hip_height := (0.47 * _h + bob + _sway.y * 0.55) if not seated else 0.5 * s
	if mode == Mode.CELEBRATE:
		hip_height = 0.5 * _h
	var hips := Vector3(_sway.x * 0.3 + sin(_time * 3.1) * 0.03 * wobble, hip_height, _sway.z * 0.25)
	var lean := Vector3(_sway.x + sin(_time * 2.3) * 0.08 * wobble, 1.0, 0.12 + _sway.z + env * 0.1)
	if seated:
		var breath := sin(_time * (2.6 + 2.4 * fatigue)) * (0.012 + 0.03 * fatigue)
		lean = Vector3(0.0, 1.0, 0.22 + breath)
	elif mode == Mode.CLINCH:
		lean.z += 0.35
	elif mode == Mode.DEJECTED:
		lean.z += 0.3
	lean = lean.normalized()
	var chest := hips + lean * (0.30 * _h)
	var head := chest + lean * (0.115 * _h) + Vector3(0.0, 0.0, 0.035 * s)

	# --- Shoulders: bladed stance, rotating into punches ---
	var blade := deg_to_rad(36.0) * _mirror
	if seated or mode == Mode.CELEBRATE or mode == Mode.DEJECTED:
		blade = 0.0
	if _punch_arm >= 0:
		var lead_arm := 0 if _mirror > 0.0 else 1
		blade += deg_to_rad(18.0 if _punch_arm == lead_arm else -62.0) * _mirror * env
	var axis := Vector3(cos(blade), 0.0, sin(blade))
	var shoulders: Array[Vector3] = [chest + axis * (0.115 * _h), chest - axis * (0.115 * _h)]

	# --- Hands ---
	var hands: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var poles: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var lead := 0 if _mirror > 0.0 else 1
	for arm in 2:
		var sx := 1.0 if arm == 0 else -1.0
		var guard_pos: Vector3
		if arm == lead:
			guard_pos = Vector3(sx * 0.07, head.y - 0.09 * s, head.z + 0.24 * s)
		else:
			guard_pos = Vector3(sx * 0.1, head.y - 0.11 * s, head.z + 0.13 * s)
		guard_pos.x += head.x
		if guarding:
			guard_pos += Vector3(-sx * 0.03, 0.05, -0.04) * s
		guard_pos.y -= (0.07 * fatigue + 0.09 * wobble) * s
		var pole := Vector3(sx * 0.6, -1.0, -0.25)

		match mode:
			Mode.SEATED:
				guard_pos = Vector3(sx * 0.2, 0.56, 0.34) * s
			Mode.CELEBRATE:
				guard_pos = Vector3(sx * 0.34, head.y + 0.38 * s, 0.05)
				pole = Vector3(sx, 0.0, -0.3)
			Mode.DEJECTED:
				guard_pos = Vector3(sx * 0.24, hips.y - 0.05, 0.08)
			Mode.CLINCH:
				if opponent != null:
					guard_pos = inverse * (opponent.body_point() + Vector3(0, 0.15, 0)) + Vector3(sx * 0.22, 0.0, 0.12)
				pole = Vector3(sx, -0.2, 0.0)
			Mode.DOWN:
				pass
		if _down_t > 0.0:
			guard_pos = guard_pos.lerp(Vector3(sx * 0.5, chest.y - 0.05, 0.02), _down_t)

		var hand := guard_pos
		if arm == _punch_arm and opponent != null and env > 0.0:
			var aim_world := opponent.body_point() if _punch_body else opponent.head_point()
			var aim := inverse * aim_world
			var reach_dir := (aim - shoulders[arm]).normalized()
			aim -= reach_dir * 0.11 * s
			hand = guard_pos.lerp(aim, env)
			if _punch_arc == "hook":
				hand.x += sx * 0.3 * sin(PI * env * 0.88) * s
				pole = pole.lerp(Vector3(sx, 0.35, -0.3), env)
			elif _punch_arc == "uppercut":
				hand.y -= 0.24 * sin(PI * env) * s
				hand.z -= 0.05 * sin(PI * env) * s
		hands[arm] = hand
		poles[arm] = pole

	# --- Feet ---
	var foot_local := [Vector3(0.115 * s, 0.045, 0.2 * s * _mirror), Vector3(-0.115 * s, 0.045, -0.2 * s * _mirror)]
	if seated:
		foot_local = [Vector3(0.2 * s, 0.045, 0.4 * s), Vector3(-0.2 * s, 0.045, 0.4 * s)]
	elif mode == Mode.CELEBRATE or mode == Mode.DEJECTED:
		foot_local = [Vector3(0.14 * s, 0.045, 0.0), Vector3(-0.14 * s, 0.045, 0.0)]
	var feet_world := _feet(frame, foot_local, delta, seated or _down_t > 0.02)

	# --- To world, with the fall rotation applied about the feet ---
	var fall := Basis(Vector3.RIGHT, -deg_to_rad(86.0) * _down_t)
	var lift := Vector3(0.0, 0.13 * _down_t * s, 0.0)
	var to_world := func(p: Vector3) -> Vector3: return frame * (fall * p + lift)

	var hips_w: Vector3 = to_world.call(hips)
	var chest_w: Vector3 = to_world.call(chest)
	var head_w: Vector3 = to_world.call(head)
	var up_w: Vector3 = (chest_w - hips_w).normalized()
	var axis_w: Vector3 = (frame.basis * (fall * axis)).normalized()
	var front_w: Vector3 = axis_w.cross(up_w).normalized()
	_head_world = head_w
	_chest_world = chest_w

	_place("waist", hips_w, chest_w)
	_orient("chest", chest_w - up_w * 0.09 * s, axis_w, up_w, front_w)
	_orient("pelvis", hips_w, axis_w, up_w, front_w)
	_orient("band", hips_w + up_w * 0.1 * s, axis_w, up_w, front_w)
	_place("neck", chest_w + up_w * 0.02 * s, head_w - up_w * 0.05 * s)

	var face_fwd: Vector3 = (frame.basis * (fall * Vector3(0, 0, 1))).normalized()
	var face_up: Vector3 = (up_w * 0.6 + (frame.basis * (fall * Vector3.UP)) * 0.4).normalized()
	var face_left := face_up.cross(face_fwd).normalized()
	face_fwd = face_left.cross(face_up).normalized()
	_head.transform = Transform3D(Basis(face_left, face_up, face_fwd), head_w)

	for arm in 2:
		var tag := "l" if arm == 0 else "r"
		var solved := _ik(shoulders[arm], hands[arm], 0.165 * _h, 0.15 * _h, poles[arm])
		var shoulder_w: Vector3 = to_world.call(shoulders[arm])
		var elbow_w: Vector3 = to_world.call(solved[0])
		var hand_w: Vector3 = to_world.call(solved[1])
		_orient("shoulder_" + tag, shoulder_w, axis_w, up_w, front_w)
		_place("upper_" + tag, shoulder_w, elbow_w)
		_place("fore_" + tag, elbow_w, hand_w)
		var fore_dir := (hand_w - elbow_w).normalized()
		var glove_side := fore_dir.cross(Vector3.UP)
		if glove_side.length() < 0.01:
			glove_side = axis_w
		glove_side = glove_side.normalized()
		_orient("glove_" + tag, hand_w + fore_dir * 0.05 * s, glove_side, fore_dir.cross(glove_side).normalized(), fore_dir)

	for leg in 2:
		var tag := "l" if leg == 0 else "r"
		var sx := 1.0 if leg == 0 else -1.0
		var hip_joint: Vector3 = to_world.call(hips + Vector3(sx * 0.09 * s, -0.03 * s, 0.0))
		var foot_w: Vector3 = feet_world[leg]
		if _down_t > 0.02 and not seated:
			foot_w = to_world.call(foot_local[leg])
		var knee_pole: Vector3 = (frame.basis * (fall * Vector3(sx * 0.25, 0.1, 1.0))).normalized()
		var solved := _ik(hip_joint, foot_w + Vector3(0, 0.03, 0), 0.245 * _h, 0.245 * _h, knee_pole)
		var knee_w: Vector3 = solved[0]
		var ankle_w: Vector3 = solved[1]
		_place("thigh_" + tag, hip_joint, knee_w)
		_place("short_" + tag, hip_joint, hip_joint.lerp(knee_w, 0.5))
		_place("shin_" + tag, knee_w, ankle_w)
		var toe_dir: Vector3 = (frame.basis * (fall * Vector3(sx * 0.25, 0.0, 1.0))).normalized()
		var boot_side := Vector3.UP.cross(toe_dir).normalized() if absf(toe_dir.y) < 0.9 else left
		_orient("boot_" + tag, ankle_w + toe_dir * 0.05 * s, boot_side, toe_dir.cross(boot_side).normalized(), toe_dir)


## Keeps feet planted and steps them when the body moves away.
func _feet(frame: Transform3D, foot_local: Array, delta: float, glued: bool) -> Array:
	var desired := [frame * (foot_local[0] as Vector3), frame * (foot_local[1] as Vector3)]
	if glued or not _feet_ready:
		_planted = desired.duplicate()
		_feet_ready = true
		_step_foot = -1
		return desired
	var out := [_planted[0], _planted[1]]
	if _step_foot >= 0:
		_step_t += delta / 0.15
		if _step_t >= 1.0:
			_planted[_step_foot] = _step_to
			out[_step_foot] = _step_to
			_step_foot = -1
		else:
			_step_to = desired[_step_foot] + (target_pos - _root) * 0.6
			out[_step_foot] = _step_from.lerp(_step_to, _step_t) + Vector3(0.0, sin(PI * _step_t) * 0.05, 0.0)
	else:
		var gap_l := (_planted[0] as Vector3).distance_to(desired[0])
		var gap_r := (_planted[1] as Vector3).distance_to(desired[1])
		if maxf(gap_l, gap_r) > 0.13:
			_step_foot = 0 if gap_l >= gap_r else 1
			_step_t = 0.0
			_step_from = _planted[_step_foot]
			_step_to = desired[_step_foot]
	return out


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


func _apply_damage_visuals() -> void:
	for side in _damage_nodes.size():
		var nodes: Dictionary = _damage_nodes[side]
		var s: float = nodes["scale"]
		var swell_amount := clampf(float(swelling[side]) / 100.0, 0.0, 1.0)
		var swell: MeshInstance3D = nodes["swell"]
		swell.visible = swell_amount > 0.12
		swell.scale = Vector3(1.3, 1.0, 0.8) * (0.012 + 0.024 * swell_amount) * s
		var gash: MeshInstance3D = nodes["gash"]
		gash.visible = float(cut[side]) > 0.0
		gash.scale = Vector3(0.012 + 0.02 * clampf(float(cut[side]) / 60.0, 0.0, 1.0), 0.004, 0.006) * s
		var bleed_amount := clampf(float(bleed[side]) / 100.0, 0.0, 1.0)
		var streak: MeshInstance3D = nodes["streak"]
		streak.visible = bleed_amount > 0.12
		streak.scale = Vector3(0.005, 0.012 + 0.05 * bleed_amount, 0.005) * s
		streak.position = Vector3(float(nodes["sx"]) * 0.046, 0.045 - 0.05 * bleed_amount, 0.093) * s


# --- Building blocks ---------------------------------------------------------

func _material(color: Color, roughness: float, sweaty: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	if sweaty:
		m.clearcoat_enabled = true
		m.clearcoat = 0.35
		m.clearcoat_roughness = 0.3
		m.rim_enabled = true
		m.rim = 0.25
	return m


func _capsule(part: String, radius: float, length: float, material: Material) -> void:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = length + radius * 2.0
	mesh.radial_segments = 20
	mesh.rings = 6
	_add(part, mesh, material)


func _ellipsoid(part: String, radii: Vector3, material: Material) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 24
	mesh.rings = 12
	var node := _add(part, mesh, material)
	node.set_meta("radii", radii)


func _add(part: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	add_child(node)
	_parts[part] = node
	return node


func _head_piece(offset: Vector3, radii: Vector3, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 24
	mesh.rings = 12
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = offset
	node.scale = radii
	_head.add_child(node)
	return node


func _place(part: String, from: Vector3, to: Vector3) -> void:
	var node: MeshInstance3D = _parts[part]
	var span := to - from
	if span.length() < 0.0005:
		return
	var dir := span.normalized()
	var facing := Basis(Vector3.RIGHT, PI) if dir.dot(Vector3.UP) < -0.9999 else Basis(Quaternion(Vector3.UP, dir))
	node.transform = Transform3D(facing, (from + to) * 0.5)


func _orient(part: String, centre: Vector3, x_axis: Vector3, y_axis: Vector3, z_axis: Vector3) -> void:
	var node: MeshInstance3D = _parts[part]
	var radii: Vector3 = node.get_meta("radii", Vector3.ONE)
	node.transform = Transform3D(Basis(x_axis * radii.x, y_axis * radii.y, z_axis * radii.z), centre)
