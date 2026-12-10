class_name FighterRig
extends Node3D
## A boxer animated in code. It is driven by a few targets (where to stand,
## who to face, where each glove should be) and solves arms and legs with
## two-bone IK, so punches reach the opponent and feet step under the body.
##
## If res://assets/models/boxer_a.glb exists (a skinned model on the standard
## skeleton, see docs/BLENDER_ASSET_SPEC.md) the IK result is written onto its
## bones, gloves are kept out of the other boxer's head and body, and
## knockdowns hand the skeleton to a physics ragdoll. Otherwise a stand-in
## built from primitive shapes is shown.
## There are still no authored animation clips: all motion here is procedural.

enum Mode { STANCE, DOWN, SEATED, CLINCH, CELEBRATE, DEJECTED }

const MODEL_PATH := "res://assets/models/boxer_a.glb"
const MODEL_HEIGHT := 1.9
const RECOLOR_SHADER := """
shader_type spatial;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec3 trunks_color : source_color = vec3(0.1, 0.1, 0.1);
uniform vec3 skin_tint : source_color = vec3(1.0, 1.0, 1.0);
void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	float blue = smoothstep(0.06, 0.22, c.b - max(c.r, c.g));
	float luma = dot(c, vec3(0.3, 0.59, 0.11));
	float skin = smoothstep(0.05, 0.2, c.r - c.b) * (1.0 - smoothstep(0.35, 0.6, c.r - c.g));
	c = mix(c, c * skin_tint, skin);
	c = mix(c, trunks_color * (0.3 + luma * 1.7), blue);
	ALBEDO = c;
	ROUGHNESS = 0.55;
	SPECULAR = 0.4;
}
"""
## Bones given a physics body for the ragdoll: [bone, radius, mass].
const RAGDOLL_BONES := [
	["Hips", 0.13, 12.0], ["Spine", 0.13, 10.0], ["Chest", 0.15, 14.0], ["Head", 0.1, 5.0],
	["UpperArm_L", 0.055, 2.5], ["LowerArm_L", 0.05, 2.0], ["UpperArm_R", 0.055, 2.5], ["LowerArm_R", 0.05, 2.0],
	["UpperLeg_L", 0.085, 8.0], ["LowerLeg_L", 0.06, 4.0], ["UpperLeg_R", 0.085, 8.0], ["LowerLeg_R", 0.06, 4.0],
]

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

# Body measurements in metres, for this boxer's height.
var _hip_h := 0.85
var _torso := 0.54
var _head_up := 0.2
var _shoulder_w := 0.2
var _upper := 0.3
var _fore := 0.27
var _thigh := 0.44
var _shin := 0.44
var _hip_w := 0.09
var _hip_drop := 0.03
var _ankle := 0.075
var _head_radius := 0.12
var _body_radius := 0.2

# Skinned model (optional).
var _model: Node3D
var _skel: Skeleton3D
var _mesh: MeshInstance3D
var _k := 1.0
var _bone: Dictionary = {}
var _rest: Dictionary = {}
var _rest_g: Dictionary = {}
var _pose: Dictionary = {}
var _head_anchor: Node3D
var _decals: Array = []
var _ragdoll: PhysicalBoneSimulator3D
var _ragdoll_on := false
var _blend := 1.0
var _blend_from: Dictionary = {}
var _knock_dir := Vector3.ZERO
static var _decal_textures: Dictionary = {}


func setup(fighter: FighterProfile) -> void:
	profile = fighter
	_h = fighter.height_cm / 100.0
	_mirror = 1.0 if fighter.stance == "orthodox" else -1.0
	var look: Dictionary = fighter.appearance
	var s := _h / 1.8
	_torso = 0.30 * _h
	_head_up = 0.115 * _h
	_shoulder_w = 0.115 * _h
	_upper = 0.165 * _h
	_fore = 0.15 * _h
	_thigh = 0.245 * _h
	_shin = 0.245 * _h
	_hip_w = 0.09 * s
	_hip_drop = 0.03 * s
	_ankle = 0.075
	_head_radius = 0.115 * s
	_body_radius = 0.19 * s
	if not _load_model(look):
		_build_primitives(look, s)
	_hip_h = _ankle + (_thigh + _shin) * 0.9 + _hip_drop
	_apply_damage_visuals()


func uses_model() -> bool:
	return _skel != null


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
	_knock_dir = -_fwd
	if opponent != null:
		var away := _root - opponent._root
		away.y = 0.0
		if away.length() > 0.05:
			_knock_dir = away.normalized()
	_start_ragdoll()


func get_up() -> void:
	mode = Mode.STANCE
	_stop_ragdoll()


func sit(stool: Vector3, look_at_point: Vector3) -> void:
	_stop_ragdoll()
	mode = Mode.SEATED
	_punch_arm = -1
	_down_t = 0.0
	snap_to(stool, look_at_point)


func stand() -> void:
	_stop_ragdoll()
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
	var follow := 1.0 - exp(-14.0 * delta)
	if mode == Mode.STANCE or mode == Mode.CLINCH:
		_root = _root.lerp(target_pos, follow)
	var want := face_point - _root
	want.y = 0.0
	if want.length() > 0.05 and mode != Mode.DOWN:
		_fwd = _fwd.lerp(want.normalized(), 1.0 - exp(-10.0 * delta)).normalized()

	_sway_vel += (-140.0 * _sway - 17.0 * _sway_vel) * delta
	_sway += _sway_vel * delta
	_sway = _sway.limit_length(0.45)

	var down_goal := 1.0 if mode == Mode.DOWN else 0.0
	var down_speed := 2.4 if down_goal > _down_t else 0.9
	_down_t = move_toward(_down_t, down_goal, down_speed * delta)
	_blend = minf(1.0, _blend + delta / 0.6)

	if _punch_arm >= 0:
		_punch_t += delta
		if _punch_t > _punch_windup + 0.05 + _punch_recover:
			_punch_arm = -1

	if _ragdoll_on:
		_track_ragdoll()
		return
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
	var wobble := 1.0 if hurt and mode == Mode.STANCE else 0.0

	# --- Hips and spine (local space) ---
	var bob := sin(_time * 2.4 + float(get_instance_id() % 7)) * (0.01 + 0.012 * fatigue)
	var hip_height := _hip_h + bob + _sway.y * 0.55
	if seated:
		hip_height = maxf(0.52 * s, _ankle + _shin * 0.75)
	elif mode == Mode.CELEBRATE:
		hip_height = _ankle + (_thigh + _shin) * 0.97 + _hip_drop
	var hips := Vector3(_sway.x * 0.3 + sin(_time * 3.1) * 0.03 * wobble, hip_height, _sway.z * 0.25)
	var lean := Vector3(_sway.x + sin(_time * 2.3) * 0.08 * wobble, 1.0, 0.14 + _sway.z + env * 0.1)
	if seated:
		var breath := sin(_time * (2.6 + 2.4 * fatigue)) * (0.012 + 0.03 * fatigue)
		lean = Vector3(0.0, 1.0, 0.22 + breath)
	elif mode == Mode.CLINCH:
		lean.z += 0.35
	elif mode == Mode.DEJECTED:
		lean.z += 0.3
	lean = lean.normalized()
	var chest := hips + lean * _torso
	var head := chest + lean * _head_up + Vector3(0.0, 0.0, 0.035 * s)

	# --- Shoulders: bladed stance, rotating into punches ---
	var blade := deg_to_rad(34.0) * _mirror
	if seated or mode == Mode.CELEBRATE or mode == Mode.DEJECTED:
		blade = 0.0
	var lead := 0 if _mirror > 0.0 else 1
	if _punch_arm >= 0:
		blade += deg_to_rad(18.0 if _punch_arm == lead else -62.0) * _mirror * env
	var axis := Vector3(cos(blade), 0.0, sin(blade))
	var shoulders: Array[Vector3] = [chest + axis * _shoulder_w, chest - axis * _shoulder_w]

	# --- Hands ---
	var hands: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var poles: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	for arm in 2:
		var sx := 1.0 if arm == 0 else -1.0
		# Guard: gloves up at the face. Lead hand out in front of the chin,
		# rear hand tucked against the cheek.
		var guard_pos: Vector3
		if arm == lead:
			guard_pos = Vector3(head.x + sx * 0.06 * s, head.y - 0.03 * s, head.z + 0.26 * s)
		else:
			guard_pos = Vector3(head.x + sx * 0.085 * s, head.y - 0.05 * s, head.z + 0.15 * s)
		if guarding:
			guard_pos += Vector3(-sx * 0.025, 0.03, -0.05) * s
		guard_pos.y -= (0.06 * fatigue + 0.1 * wobble) * s
		var pole := Vector3(sx * 0.5, -1.0, -0.2)

		match mode:
			Mode.SEATED:
				guard_pos = Vector3(sx * 0.2 * s, hip_height + 0.08 * s, 0.34 * s)
			Mode.CELEBRATE:
				guard_pos = Vector3(sx * 0.36 * s, head.y + 0.36 * s, 0.05)
				pole = Vector3(sx, 0.0, -0.3)
			Mode.DEJECTED:
				guard_pos = Vector3(sx * 0.26 * s, hips.y - 0.05, 0.1)
			Mode.CLINCH:
				if opponent != null:
					guard_pos = inverse * (opponent.body_point() + Vector3(0, 0.15, 0)) + Vector3(sx * 0.24, 0.0, 0.12)
				pole = Vector3(sx, -0.2, 0.0)
		if _down_t > 0.0:
			guard_pos = guard_pos.lerp(Vector3(sx * 0.5, chest.y - 0.05, 0.02), _down_t)

		var hand := guard_pos
		var punching := arm == _punch_arm and opponent != null and env > 0.0
		if punching:
			var aim := inverse * (opponent.body_point() if _punch_body else opponent.head_point())
			hand = guard_pos.lerp(aim, env)
			if _punch_arc == "hook":
				hand.x += sx * 0.3 * sin(PI * env * 0.88) * s
				pole = pole.lerp(Vector3(sx, 0.35, -0.3), env)
			elif _punch_arc == "uppercut":
				hand.y -= 0.24 * sin(PI * env) * s
				hand.z -= 0.05 * sin(PI * env) * s
		# Collision: a glove stops at the surface of the other boxer's head and
		# body instead of passing through, and never sinks into our own head.
		if opponent != null and mode != Mode.SEATED:
			hand = _push_out(hand, inverse * opponent.head_point(), opponent._head_radius + 0.085 * s)
			hand = _push_out(hand, inverse * opponent.body_point(), opponent._body_radius + 0.07 * s)
		if not punching:
			hand = _push_out(hand, head, _head_radius + 0.07 * s)
		hands[arm] = hand
		poles[arm] = pole

	# --- Feet ---
	var foot_local: Array[Vector3] = [Vector3(0.115 * s, _ankle, 0.2 * s * _mirror), Vector3(-0.115 * s, _ankle, -0.2 * s * _mirror)]
	if seated:
		foot_local[0] = Vector3(0.2 * s, _ankle, 0.42 * s)
		foot_local[1] = Vector3(-0.2 * s, _ankle, 0.42 * s)
	elif mode == Mode.CELEBRATE or mode == Mode.DEJECTED:
		foot_local[0] = Vector3(0.14 * s, _ankle, 0.0)
		foot_local[1] = Vector3(-0.14 * s, _ankle, 0.0)
	var glued := seated or _down_t > 0.02
	var feet_world := _feet(frame, foot_local, delta, glued)
	var feet: Array[Vector3] = [foot_local[0], foot_local[1]]
	if not glued:
		feet[0] = inverse * (feet_world[0] as Vector3)
		feet[1] = inverse * (feet_world[1] as Vector3)

	var fall := Basis(Vector3.RIGHT, -deg_to_rad(86.0) * _down_t)
	var lift := Vector3(0.0, 0.13 * _down_t * s, 0.0)
	if _skel != null:
		_pose_skeleton(frame, fall, lift, hips, lean, axis, hands, poles, feet)
	else:
		_pose_primitives(frame, fall, lift, hips, chest, head, axis, shoulders, hands, poles, feet)


static func _push_out(point: Vector3, centre: Vector3, radius: float) -> Vector3:
	var offset := point - centre
	var dist := offset.length()
	if dist >= radius or dist < 0.0001:
		return point
	return centre + offset / dist * radius


## Keeps feet planted and steps them when the body moves away.
func _feet(frame: Transform3D, foot_local: Array[Vector3], delta: float, glued: bool) -> Array:
	var desired := [frame * foot_local[0], frame * foot_local[1]]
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
			_step_to = (desired[_step_foot] as Vector3) + (target_pos - _root) * 0.6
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


# --- Skinned model -------------------------------------------------------------

func _load_model(look: Dictionary) -> bool:
	if not ResourceLoader.exists(MODEL_PATH):
		return false
	var packed := load(MODEL_PATH) as PackedScene
	if packed == null:
		return false
	_model = packed.instantiate() as Node3D
	add_child(_model)
	_skel = _find(_model, "Skeleton3D") as Skeleton3D
	_mesh = _find(_model, "MeshInstance3D") as MeshInstance3D
	if _skel == null or _mesh == null or _skel.find_bone("Hips") < 0:
		_model.queue_free()
		_model = null
		_skel = null
		return false
	_k = _h / MODEL_HEIGHT
	for n in _skel.get_bone_count():
		var bone_name := _skel.get_bone_name(n)
		_bone[bone_name] = n
		_rest[bone_name] = _skel.get_bone_rest(n)
		_rest_g[bone_name] = _skel.get_bone_global_rest(n)

	# Measurements from the model's own skeleton, so nothing stretches.
	var hips_r: Vector3 = (_rest_g["Hips"] as Transform3D).origin
	var shoulder_r: Vector3 = (_rest_g["UpperArm_L"] as Transform3D).origin
	var elbow_r: Vector3 = (_rest_g["LowerArm_L"] as Transform3D).origin
	var wrist_r: Vector3 = (_rest_g["Hand_L"] as Transform3D).origin
	var leg_r: Vector3 = (_rest_g["UpperLeg_L"] as Transform3D).origin
	var knee_r: Vector3 = (_rest_g["LowerLeg_L"] as Transform3D).origin
	var ankle_r: Vector3 = (_rest_g["Foot_L"] as Transform3D).origin
	var head_r: Vector3 = (_rest_g["Head"] as Transform3D).origin
	_torso = (shoulder_r.y - hips_r.y) * _k
	_shoulder_w = absf(shoulder_r.x) * _k
	_head_up = (head_r.y + 0.06 - shoulder_r.y) * _k
	_upper = shoulder_r.distance_to(elbow_r) * _k
	_fore = (elbow_r.distance_to(wrist_r) + 0.17) * _k
	_thigh = leg_r.distance_to(knee_r) * _k
	_shin = knee_r.distance_to(ankle_r) * _k
	_hip_w = absf(leg_r.x) * _k
	_hip_drop = (hips_r.y - leg_r.y) * _k
	_ankle = ankle_r.y * _k
	_head_radius = 0.125 * _k
	_body_radius = 0.2 * _k

	# Same model for both boxers for now: recolour the trunks per fighter.
	var source := _mesh.get_active_material(0) as BaseMaterial3D
	if source != null and source.albedo_texture != null:
		var shader := Shader.new()
		shader.code = RECOLOR_SHADER
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("albedo_tex", source.albedo_texture)
		material.set_shader_parameter("trunks_color", Color(str(look.get("trunks", "#16161a"))))
		material.set_shader_parameter("skin_tint", Color(str(look.get("skin_tint", "#ffffff"))))
		_mesh.material_override = material

	_head_anchor = Node3D.new()
	add_child(_head_anchor)
	_build_decals()
	_build_ragdoll()
	return true


func _find(node: Node, type_name: String) -> Node:
	if node.is_class(type_name):
		return node
	for child in node.get_children():
		var found := _find(child, type_name)
		if found != null:
			return found
	return null


static func _rot(side: Vector3, up: Vector3) -> Basis:
	var y := up.normalized()
	var x := (side - y * side.dot(y)).normalized()
	return Basis(x, y, x.cross(y))


## Writes a bone's pose, given in the model's own space, blending out of the ragdoll.
func _set_bone(bone_name: String, pose: Transform3D) -> void:
	_pose[bone_name] = pose
	var index: int = _bone[bone_name]
	var parent_index := _skel.get_bone_parent(index)
	var local := pose
	if parent_index >= 0:
		local = (_pose[_skel.get_bone_name(parent_index)] as Transform3D).affine_inverse() * pose
	var position_l := local.origin
	var rotation_l := local.basis.orthonormalized().get_rotation_quaternion()
	if _blend < 1.0 and _blend_from.has(bone_name):
		var from: Transform3D = _blend_from[bone_name]
		var t := _blend * _blend * (3.0 - 2.0 * _blend)
		position_l = from.origin.lerp(position_l, t)
		rotation_l = from.basis.orthonormalized().get_rotation_quaternion().slerp(rotation_l, t)
	_skel.set_bone_pose_position(index, position_l)
	_skel.set_bone_pose_rotation(index, rotation_l)


## Where a bone sits if it simply follows its (already posed) parent.
func _follow(bone_name: String) -> Transform3D:
	var index: int = _bone[bone_name]
	var parent_name := _skel.get_bone_name(_skel.get_bone_parent(index))
	var parent_pose: Transform3D = _pose[parent_name]
	var rest_pose: Transform3D = _rest[bone_name]
	return parent_pose * rest_pose


## Points a bone at a target with the smallest turn from where it would rest.
func _aim_bone(bone_name: String, child_name: String, toward: Vector3) -> Transform3D:
	var base := _follow(bone_name)
	var child_rest: Transform3D = _rest[child_name]
	var rest_dir := (base.basis * child_rest.origin).normalized()
	var want := toward - base.origin
	if want.length() < 0.0001 or rest_dir.dot(want.normalized()) < -0.9995:
		_set_bone(bone_name, base)
		return base
	var turn := Basis(Quaternion(rest_dir, want.normalized()))
	var pose := Transform3D(turn * base.basis, base.origin)
	_set_bone(bone_name, pose)
	return pose


func _pose_skeleton(frame: Transform3D, fall: Basis, lift: Vector3, hips: Vector3, lean: Vector3, axis: Vector3, hands: Array[Vector3], poles: Array[Vector3], feet: Array[Vector3]) -> void:
	# The model node carries position and facing; height scale goes on the root
	# bone so the physics bodies of the ragdoll are never scaled.
	var holder := frame * Transform3D(fall, lift)
	_model.transform = holder
	_pose.clear()
	var size := Vector3.ONE * _k

	var r_hips := _rot(Vector3.RIGHT.lerp(axis, 0.35), lean)
	var r_chest := _rot(axis, lean)
	var r_spine := Basis(r_hips.get_rotation_quaternion().slerp(r_chest.get_rotation_quaternion(), 0.5))
	var r_head := _rot(Vector3.RIGHT.lerp(axis, 0.2), lean * 0.45 + Vector3.UP * 0.55)
	var r_neck := Basis(r_chest.get_rotation_quaternion().slerp(r_head.get_rotation_quaternion(), 0.5))

	var hips_rest: Transform3D = _rest_g["Hips"]
	_skel.set_bone_pose_scale(_bone["Hips"], size)
	_set_bone("Hips", Transform3D((r_hips * hips_rest.basis).scaled(size), hips))
	var torso := [["Spine", r_spine], ["Chest", r_chest], ["Neck", r_neck], ["Head", r_head]]
	for entry: Array in torso:
		var bone_name := str(entry[0])
		var turn: Basis = entry[1]
		var rest_pose: Transform3D = _rest_g[bone_name]
		_set_bone(bone_name, Transform3D((turn * rest_pose.basis).scaled(size), _follow(bone_name).origin))

	for arm in 2:
		var tag := "L" if arm == 0 else "R"
		_set_bone("Shoulder_" + tag, _follow("Shoulder_" + tag))
		var shoulder := _follow("UpperArm_" + tag).origin
		var solved := _ik(shoulder, hands[arm], _upper, _fore, poles[arm])
		_aim_bone("UpperArm_" + tag, "LowerArm_" + tag, solved[0])
		_aim_bone("LowerArm_" + tag, "Hand_" + tag, solved[1])
		_set_bone("Hand_" + tag, _follow("Hand_" + tag))

	for leg in 2:
		var tag := "L" if leg == 0 else "R"
		var sx := 1.0 if leg == 0 else -1.0
		var hip_joint := _follow("UpperLeg_" + tag).origin
		var solved := _ik(hip_joint, feet[leg], _thigh, _shin, Vector3(sx * 0.3, 0.1, 1.0))
		_aim_bone("UpperLeg_" + tag, "LowerLeg_" + tag, solved[0])
		_aim_bone("LowerLeg_" + tag, "Foot_" + tag, solved[1])
		# Feet stay flat on the canvas.
		var foot_rest: Transform3D = _rest_g["Foot_" + tag]
		_set_bone("Foot_" + tag, Transform3D(foot_rest.basis.scaled(size), _follow("Foot_" + tag).origin))

	var head_pose: Transform3D = _pose["Head"]
	var chest_pose: Transform3D = _pose["Chest"]
	var head_rest: Transform3D = _rest_g["Head"]
	_head_world = holder * (head_pose.origin + r_head * Vector3(0.0, 0.07, 0.02) * _k)
	_chest_world = holder * (chest_pose.origin + r_chest * Vector3(0.0, 0.2, 0.0) * _k)
	_head_anchor.transform = holder * (head_pose * head_rest.affine_inverse())


# --- Ragdoll -------------------------------------------------------------------

func _build_ragdoll() -> void:
	_ragdoll = PhysicalBoneSimulator3D.new()
	_skel.add_child(_ragdoll)
	for entry: Array in RAGDOLL_BONES:
		var bone_name := str(entry[0])
		if not _bone.has(bone_name):
			continue
		var index: int = _bone[bone_name]
		# Shape runs from this bone toward its first child.
		var length := 0.2
		var child_dir := Vector3.UP
		var children := _skel.get_bone_children(index)
		if children.size() > 0:
			var offset := _skel.get_bone_rest(children[0]).origin
			length = maxf(0.08, offset.length())
			child_dir = offset.normalized()
		var body := PhysicalBone3D.new()
		body.bone_name = bone_name
		body.mass = float(entry[2])
		body.joint_type = PhysicalBone3D.JOINT_TYPE_NONE if bone_name == "Hips" else PhysicalBone3D.JOINT_TYPE_CONE
		body.collision_layer = 2
		body.collision_mask = 1
		body.linear_damp = 0.4
		body.angular_damp = 2.5
		var shape := CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = float(entry[1])
		capsule.height = maxf(length, capsule.radius * 2.0 + 0.01)
		shape.shape = capsule
		var facing := Basis(Vector3.RIGHT, PI) if child_dir.dot(Vector3.UP) < -0.999 else Basis(Quaternion(Vector3.UP, child_dir))
		shape.transform = Transform3D(facing, child_dir * length * 0.5)
		body.add_child(shape)
		_ragdoll.add_child(body)
		if body.joint_type == PhysicalBone3D.JOINT_TYPE_CONE:
			body.set("joint_constraints/swing_span", 50.0 if bone_name.begins_with("Upper") else 35.0)
			body.set("joint_constraints/twist_span", 30.0)


func _start_ragdoll() -> void:
	if _ragdoll == null or _ragdoll_on:
		return
	_ragdoll_on = true
	_ragdoll.physical_bones_start_simulation()
	for child in _ragdoll.get_children():
		var body := child as PhysicalBone3D
		if body == null:
			continue
		var push := 1.0
		if body.bone_name == "Head" or body.bone_name == "Chest":
			push = 3.2
		body.apply_central_impulse((_knock_dir * 1.4 + Vector3(0, 0.25, 0)) * body.mass * push * 0.6)


func _stop_ragdoll() -> void:
	if not _ragdoll_on:
		return
	_ragdoll_on = false
	# Remember where the ragdoll left every bone so the animation can take over smoothly.
	_blend_from.clear()
	for bone_name: String in _bone:
		_blend_from[bone_name] = _skel.get_bone_pose(_bone[bone_name])
	_ragdoll.physical_bones_stop_simulation()
	_blend = 0.0
	_down_t = 0.0
	_feet_ready = false


func _track_ragdoll() -> void:
	var skeleton_world := _skel.global_transform
	var head_pose := _skel.get_bone_global_pose(_bone["Head"])
	var head_rest: Transform3D = _rest_g["Head"]
	_head_world = skeleton_world * head_pose.origin
	_chest_world = skeleton_world * _skel.get_bone_global_pose(_bone["Chest"]).origin
	_head_anchor.global_transform = skeleton_world * (head_pose * head_rest.affine_inverse())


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
		var specs := [
			["bruise", Vector3(sx * 0.043, 1.768, 0.1), Vector3(0.075, 0.1, 0.065)],
			["cut", Vector3(sx * 0.046, 1.797, 0.1), Vector3(0.05, 0.1, 0.022)],
			["blood", Vector3(sx * 0.052, 1.745, 0.1), Vector3(0.024, 0.1, 0.1)],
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
	if _skel != null:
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
		return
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


func _set_decal(node: Variant, amount: float) -> void:
	var decal := node as Decal
	decal.visible = amount > 0.06
	decal.albedo_mix = amount
	decal.modulate = Color(1, 1, 1, amount)


# --- Primitive stand-in (used only when no model is present) --------------------

func _build_primitives(look: Dictionary, s: float) -> void:
	var skin := _material(Color(str(look.get("skin", "#b07a55"))), 0.42, true)
	var trunks := _material(Color(str(look.get("trunks", "#222222"))), 0.7)
	var trim := _material(Color(str(look.get("trim", "#c9a24a"))), 0.6)
	var gloves := _material(Color(str(look.get("gloves", "#7a1515"))), 0.32)
	var boots := _material(Color("#141414"), 0.5)
	var hair := _material(Color("#17110d"), 0.9)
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


func _pose_primitives(frame: Transform3D, fall: Basis, lift: Vector3, hips: Vector3, chest: Vector3, head: Vector3, axis: Vector3, shoulders: Array[Vector3], hands: Array[Vector3], poles: Array[Vector3], feet: Array[Vector3]) -> void:
	var s := _h / 1.8
	var left := frame.basis.x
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
		var solved := _ik(shoulders[arm], hands[arm], _upper, _fore, poles[arm])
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
		var hip_joint: Vector3 = to_world.call(hips + Vector3(sx * _hip_w, -_hip_drop, 0.0))
		var foot_w: Vector3 = to_world.call(feet[leg])
		var knee_pole: Vector3 = (frame.basis * (fall * Vector3(sx * 0.25, 0.1, 1.0))).normalized()
		var solved := _ik(hip_joint, foot_w, _thigh, _shin, knee_pole)
		var knee_w: Vector3 = solved[0]
		var ankle_w: Vector3 = solved[1]
		_place("thigh_" + tag, knee_w, hip_joint)
		_place("short_" + tag, hip_joint.lerp(knee_w, 0.5), hip_joint)
		_place("shin_" + tag, ankle_w, knee_w)
		var toe_dir: Vector3 = (frame.basis * (fall * Vector3(sx * 0.25, 0.0, 1.0))).normalized()
		var boot_side := Vector3.UP.cross(toe_dir).normalized() if absf(toe_dir.y) < 0.9 else left
		_orient("boot_" + tag, ankle_w - Vector3(0, 0.03, 0) + toe_dir * 0.05 * s, boot_side, toe_dir.cross(boot_side).normalized(), toe_dir)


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
