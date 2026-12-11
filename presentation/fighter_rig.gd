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

enum Mode { STANCE, DOWN, SEATED, CLINCH, CELEBRATE, DEJECTED, SHOW }

const MODEL_PATH := "res://assets/models/boxer_a.glb"     # first body; also carries the clip library
const BODIES_PATH := "res://data/boxer_models.json"
const CLIP_HIPS_HEIGHT := 1.05                             # hips height of the body the clips were built on
const MAP_PATH := "res://data/animation_map.json"
const MODEL_HEIGHT := 1.9
const P := "mixamorig_"
## Bodies with a kit mask (tools/build_kit_masks.py): trunks, gloves and boots take any
## colour while keeping their painted folds and trim; bare skin takes a tone, and shines
## with sweat and flushes as the boxer tires.
const KIT_SHADER := """
shader_type spatial;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D kit_mask : filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform bool use_normal = false;
uniform vec3 trunks_color : source_color = vec3(0.1);
uniform vec3 glove_color : source_color = vec3(0.5, 0.05, 0.05);
uniform vec3 boot_color : source_color = vec3(0.05);
uniform vec3 brightness = vec3(0.1);      // painted brightness of each part, linear
uniform vec3 skin_tint = vec3(1.0);
uniform float sweat = 0.0;
// Injuries (tools/build_damage_maps.py). damage_tex: R bruise, G cut and blood, B scar,
// A scrape, each a growth map (bright = shows when mild, dim = only when severe).
// region_tex says which place a texel belongs to, so every place has its own severity.
uniform sampler2D damage_tex : filter_linear;
uniform sampler2D damage_tex_b : filter_linear;      // the same marks turned, shrunk and shifted,
uniform sampler2D damage_tex_c : filter_linear;      // so no two fights mark a face alike
uniform int bruise_variant[10];  // which of the three each place uses tonight
uniform int wound_variant[7];
uniform int scar_variant[7];     // fixed for the boxer's whole career
uniform sampler2D region_tex : filter_nearest;
uniform bool use_damage = false;
uniform float bruise[10];        // severity 0..3 per bruise place (index 0 unused)
uniform float wound[7];          // severity 0..3 per wound place
uniform float blood[7];          // 0..1: how wet the wound is right now
uniform float scar[7];           // 0..3, permanent
float shown(float g, float severity) {
	// g 0.72+ appears when mild, about 0.4 when moderate, about 0.07 only when severe
	float need = max(0.0, 0.72 - g) / 0.33;
	return smoothstep(0.0, 0.9, severity - need) * smoothstep(0.03, 0.14, g);
}
float spread(float g, float severity) {
	// soft marks: a threshold sinks through the blob as severity rises
	float low = mix(0.62, -0.12, clamp(severity / 3.0, 0.0, 1.0));
	return smoothstep(low, low + 0.45, g) * clamp(severity * 2.0, 0.0, 1.0);
}
void fragment() {
	vec3 base = texture(albedo_tex, UV).rgb;
	vec4 mask = texture(kit_mask, UV);
	float lum = dot(base, vec3(0.3, 0.59, 0.11));
	vec3 shade = clamp(vec3(lum) / max(brightness, vec3(0.012)), 0.0, 2.2);
	vec3 c = base;
	// Tired skin flushes; wet skin is a little darker.
	c = mix(c, c * skin_tint * mix(vec3(1.0), vec3(1.06, 0.95, 0.93), sweat) * mix(1.0, 0.9, sweat), mask.a);
	c = mix(c, trunks_color * shade.r, mask.r);
	c = mix(c, glove_color * shade.g, mask.g);
	c = mix(c, boot_color * shade.b, mask.b);
	float rough = mix(0.78, mix(0.66, 0.4, sweat), mask.a);
	float height = 0.0;
	if (use_damage) {
		vec4 d0 = texture(damage_tex, UV);
		vec4 d1 = texture(damage_tex_b, UV);
		vec4 d2 = texture(damage_tex_c, UV);
		vec3 ids = texture(region_tex, UV).rgb * (255.0 / 20.0);
		int bi = int(ids.r + 0.5); int wi = int(ids.g + 0.5); int si = int(ids.b + 0.5);
		int bv = bruise_variant[bi]; int wv = wound_variant[wi]; int sv = scar_variant[si];
		vec4 dmg = vec4(bv == 0 ? d0.r : (bv == 1 ? d1.r : d2.r), wv == 0 ? d0.g : (wv == 1 ? d1.g : d2.g),
			sv == 0 ? d0.b : (sv == 1 ? d1.b : d2.b), wv == 0 ? d0.a : (wv == 1 ? d1.a : d2.a));
		float skin_here = mask.a;
		// Bruise: a tint multiplied into the skin, so it reads on any tone: yellow and
		// red when fresh and mild, deep purple-black when severe.
		float b_sev = bruise[bi];
		float b = spread(dmg.r, b_sev) * skin_here;
		float deep = clamp((b_sev - 0.4) / 2.4, 0.0, 1.0) * (0.75 + 0.25 * dmg.r);
		vec3 tint = mix(vec3(0.9, 0.62, 0.6), vec3(0.3, 0.16, 0.34), deep);
		c *= mix(vec3(1.0), tint, clamp(b * 1.15, 0.0, 1.0));
		height += b * 0.25;
		// Scar: paler, tighter, shinier skin. It never heals.
		float s = shown(dmg.b, scar[si]) * skin_here;
		c = mix(c, c * 1.22 + vec3(0.07, 0.035, 0.035), s * 0.8);
		rough = mix(rough, 0.35, s * 0.6);
		height += s * 0.6;
		// Scrape: raw, reddened skin.
		float a = spread(dmg.a, wound[wi]) * skin_here;
		c = mix(c, vec3(0.42, 0.06, 0.05), a * 0.4);
		// Cut: the wound stays once it has opened; how far it spreads and how wet it is
		// follow the bleeding, which is what the corner can stop.
		float wet = blood[wi];
		float w = shown(dmg.g, wound[wi] * mix(0.45, 1.0, wet)) * skin_here;
		c = mix(c, mix(vec3(0.16, 0.03, 0.03), vec3(0.42, 0.005, 0.01), wet), w * 0.95);
		rough = mix(rough, mix(0.7, 0.12, wet), w);
		height -= w * 0.5;
	}
	ALBEDO = c;
	// Sweat: skin goes from matte to wet.
	ROUGHNESS = rough;
	SPECULAR = mix(0.4, mix(0.45, 0.6, sweat), mask.a);
	CLEARCOAT = mask.a * sweat * 0.3;          // the film of water over the skin
	if (use_damage && !use_normal) {
		// Raised bruises and scars, sunken cuts: bend the light from the height alone.
		vec3 px = dFdx(VERTEX); vec3 py = dFdy(VERTEX);
		vec3 r1 = cross(py, NORMAL); vec3 r2 = cross(NORMAL, px);
		float det = dot(px, r1);
		vec3 grad = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
		NORMAL = normalize(abs(det) * NORMAL - 0.004 * grad);
	}
	CLEARCOAT_ROUGHNESS = 0.25;
	if (use_normal) { NORMAL_MAP = texture(normal_tex, UV).rgb; }
}
"""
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
const BODY_ROOM := 0.3            # extra metres between the two when the simulation has them at close range
const CHEST_ROOM := 0.58          # nearest two chests may come (centre to centre), metres at model scale
const HEAD_ROOM := 0.3
var ring_limit := 2.55            # how far from the centre a body may stand (set from the ring)
var raise_arm := -1               # 0 left, 1 right: that arm goes straight up (the decision)
var _raise := 0.0
var _raise_side := 0
var _wrist_world := Vector3.ZERO
var _alive := 0.0
var _step_in := 0.0
@onready var _rhythm := randf() * TAU
var _push := Vector3.ZERO         # collision correction, eased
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
var _show_clip := ""
var _build := 1.0                        # width and depth of the body relative to its height
var _skin_material: ShaderMaterial
var _sweat := 0.0
var _drip: CPUParticles3D                # sweat running off the chin once he is soaked
static var _drop_mesh: SphereMesh
var _show_loop := Vector2.ZERO           # when set, only this stretch of the clip repeats
var _delta := 0.016
var _clinch := 0.0                       # 0..1, how far into the clinch hold he is
var _foot_lock: Array = [null, null]     # world position of each ankle while that foot is planted
var _foot_slip: Array = [Vector3.ZERO, Vector3.ZERO]
var _foot_blend: Array = [0.0, 0.0]
const FOOT_BLEND := 0.17
## Replay: the last few seconds of finished poses are kept so a knockdown can be shown again.
const HISTORY_SECONDS := 18.0       # long enough to still hold the punch after a full count
var clock := 0.0                         # set by the fight scene every frame
var recording := false
var _history: Array = []                 # [time, model transform, Array of bone global poses]
var _replay: Array = []                  # the two frames being shown and the blend between them
## Developer measure: metres a planted foot slid, and seconds it was planted.
var foot_slide := 0.0
var foot_planted_time := 0.0
var _foot_seen: Array = [null, null]
var _foot_home: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]      # where the stance wants each foot
var _foot_behind: Array[float] = [0.0, 0.0]
var _model_height := MODEL_HEIGHT
var _floor := 0.0           # lowest point of the model's feet, in model space
var _hips_scale := 1.0      # this body's leg length relative to the clips' body
var _eyes: Array = [Vector3(0.043, 1.768, 0.1), Vector3(-0.043, 1.768, 0.1)]
static var _shared_clips: AnimationLibrary

var _rest_g: Dictionary = {}
var _head_anchor: Node3D
var injuries: Dictionary = {}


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
	_build = clampf(float(look.get("build", 1.0)), 0.85, 1.15)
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
	elif source != null and source.albedo_texture != null and body.has("kit_mask") and str(look.get("kit", "")) != "painted":
		var kit_shader := Shader.new()
		kit_shader.code = KIT_SHADER
		_skin_material = ShaderMaterial.new()
		_skin_material.shader = kit_shader
		_skin_material.set_shader_parameter("albedo_tex", source.albedo_texture)
		_skin_material.set_shader_parameter("kit_mask", load(str(body["kit_mask"])))
		if source.normal_texture != null:
			_skin_material.set_shader_parameter("normal_tex", source.normal_texture)
			_skin_material.set_shader_parameter("use_normal", true)
		_skin_material.set_shader_parameter("trunks_color", Color(str(look.get("trunks", "#16161a"))))
		_skin_material.set_shader_parameter("glove_color", Color(str(look.get("gloves", "#7a1515"))))
		_skin_material.set_shader_parameter("boot_color", Color(str(look.get("boots", look.get("trunks", "#16161a")))))
		var painted: Dictionary = body.get("kit_brightness", {})
		var refs := Vector3.ZERO
		var parts := ["trunks", "gloves", "boots"]
		for part in 3:
			refs[part] = pow(float(painted.get(parts[part], 0.3)), 2.2)     # stored as sRGB brightness
		_skin_material.set_shader_parameter("brightness", refs)
		# Skin tone: the fighter's tone relative to the tone painted on this body.
		var wanted := Color(str(look.get("skin", body.get("skin", "#b98562")))).srgb_to_linear()
		var have := Color(str(body.get("skin", "#b98562"))).srgb_to_linear()
		_skin_material.set_shader_parameter("skin_tint", Vector3(clampf(wanted.r / maxf(have.r, 0.02), 0.35, 1.6), clampf(wanted.g / maxf(have.g, 0.02), 0.35, 1.6), clampf(wanted.b / maxf(have.b, 0.02), 0.35, 1.6)))
		if body.has("damage_map"):
			var map_path := str(body["damage_map"])
			_skin_material.set_shader_parameter("damage_tex", load(map_path))
			_skin_material.set_shader_parameter("damage_tex_b", load(map_path.replace("_damage.png", "_damage_b.png")))
			_skin_material.set_shader_parameter("damage_tex_c", load(map_path.replace("_damage.png", "_damage_c.png")))
			set_injury_look(0, hash(fighter.id))
			_skin_material.set_shader_parameter("region_tex", load(str(body["damage_regions"])))
			_skin_material.set_shader_parameter("use_damage", true)
		_mesh.material_override = _skin_material

	_head_anchor = Node3D.new()
	add_child(_head_anchor)
	_drip = _droplets(10, 0.7)
	_drip.position = Vector3(0, (_eyes[0] as Vector3).y - 0.11 * _model_height / MODEL_HEIGHT, (_eyes[0] as Vector3).z - 0.02)
	_drip.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_drip.emission_sphere_radius = 0.07
	_drip.initial_velocity_min = 0.05
	_drip.initial_velocity_max = 0.25
	_drip.emitting = false
	_head_anchor.add_child(_drip)
	var modifier := RigModifier.new()
	modifier.rig = self
	_skel.add_child(modifier)
	_play_base(str(_map.get("idle", "")), 0.0)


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
	# A plain walk (for the walk to the ring) comes from the referee's clips, refitted to
	# the leg length the boxing clips assume.
	var other := (load("res://assets/models/referee.glb") as PackedScene).instantiate()
	var other_skel := other.find_child("Skeleton3D", true, false) as Skeleton3D
	var other_player := other.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for pair: Array in [["walk", "walk"], ["idle", "stand"]]:
		if other_player == null or not other_player.has_animation(str(pair[0])) or _shared_clips.has_animation(str(pair[1])):
			continue
		var fit := CLIP_HIPS_HEIGHT / maxf(other_skel.get_bone_global_rest(other_skel.find_bone(P + "Hips")).origin.y, 0.1)
		var walk := other_player.get_animation(str(pair[0])).duplicate(true) as Animation
		for track in range(walk.get_track_count() - 1, -1, -1):
			var kind := walk.track_get_type(track)
			var is_hips := str(walk.track_get_path(track)).ends_with(P + "Hips")
			if kind == Animation.TYPE_SCALE_3D or (kind == Animation.TYPE_POSITION_3D and not is_hips):
				walk.remove_track(track)
			elif kind == Animation.TYPE_POSITION_3D:
				for key in walk.track_get_key_count(track):
					walk.track_set_key_value(track, key, (walk.track_get_key_value(track, key) as Vector3) * fit)
		walk.loop_mode = Animation.LOOP_LINEAR
		_shared_clips.add_animation(str(pair[1]), walk)
	other.free()
	# Clips made for this game on a boxer's own body (blender/retarget_meshy_clip.py): the clinch.
	if ResourceLoader.exists("res://assets/models/boxer_clips_extra.glb"):
		var extra := (load("res://assets/models/boxer_clips_extra.glb") as PackedScene).instantiate()
		var extra_skel := extra.find_child("Skeleton3D", true, false) as Skeleton3D
		var extra_player := extra.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var extra_fit := CLIP_HIPS_HEIGHT / maxf(extra_skel.get_bone_global_rest(extra_skel.find_bone(P + "Hips")).origin.y, 0.1)
		for clip_name in extra_player.get_animation_list():
			if _shared_clips.has_animation(clip_name):
				continue
			var clip := extra_player.get_animation(clip_name).duplicate(true) as Animation
			for track in range(clip.get_track_count() - 1, -1, -1):
				var kind := clip.track_get_type(track)
				var is_hips := str(clip.track_get_path(track)).ends_with(P + "Hips")
				if kind == Animation.TYPE_SCALE_3D or (kind == Animation.TYPE_POSITION_3D and not is_hips):
					clip.remove_track(track)
				elif kind == Animation.TYPE_POSITION_3D:
					for key in clip.track_get_key_count(track):
						clip.track_set_key_value(track, key, (clip.track_get_key_value(track, key) as Vector3) * extra_fit)
			clip.loop_mode = Animation.LOOP_PINGPONG
			_shared_clips.add_animation(clip_name, clip)
		extra.free()
	return _shared_clips


func wrist_point() -> Vector3:
	return _wrist_world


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
	_foot_lock = [null, null]
	_foot_blend = [0.0, 0.0]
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
			# The reaction clip carries the body; the spring only adds the snap of the head.
			# (Together at full strength they folded him backwards at the waist.)
			if is_body:
				_sway_vel += Vector3(0.0, -0.3, -0.2) * force
			else:
				_sway_vel += Vector3(-from_side * 0.55, -0.1, -0.6) * force
			var group := "body" if is_body else "head_light"
			if is_body and damage >= 11.0:
				group = "body_big"
			elif not is_body and damage >= 12.0:
				group = "head_big"
			elif not is_body and damage >= 6.5:
				group = "head_medium"
			# A light shot does not stop a boxer who is already punching.
			if _punch.is_empty() or damage >= 6.0:
				_play_reaction(group, 0.4 + 0.025 * damage)
		"blocked":
			_sway_vel += Vector3(0.0, 0.0, -0.6)
			if _punch.is_empty():
				_play_reaction("block", 0.4)
		"parried":
			_sway_vel += Vector3(-from_side * 1.0, 0.0, -0.3)
		"slipped", "ducked", "weaved":
			# Head movement from the motion-capture dodges; the spring lean only fills in
			# when he is busy punching and cannot break off into a dodge.
			if not (_punch.is_empty() and _play_evade(result)):
				match result:
					"slipped":
						_sway_vel += Vector3(-from_side * 3.4, -0.5, 0.0)
					"ducked":
						_sway_vel += Vector3(0.0, -3.4, 1.2)
					"weaved":
						_sway_vel += Vector3(-from_side * 2.6, -2.4, 0.6)
			elif result == "slipped":
				_sway_vel += Vector3(-from_side * 1.6, 0.0, 0.0)


## Plays the stretch of a dodge clip mapped to this kind of evasion.
func _play_evade(kind: String) -> bool:
	if mode != Mode.STANCE:
		return false
	var segment: Dictionary = (_map.get("evade", {}) as Dictionary).get(kind, {})
	var clip := str(segment.get("clip", ""))
	if clip == "" or not _player.has_animation(clip):
		return false
	var rate := float(segment.get("speed", 1.5))
	_player.speed_scale = rate
	_player.play(clip, 0.06)
	_player.seek(float(segment["start"]), true)
	_react_left = (float(segment["end"]) - float(segment["start"])) / rate
	_base_clip = ""
	return true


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


## Plays a clip for show (warming up in the corner, a taunt for the camera).
func perform(clip: String) -> void:
	if not _player.has_animation(clip):
		return
	mode = Mode.SHOW
	_show_clip = clip
	_show_loop = Vector2.ZERO
	_punch = {}
	_react_left = 0.0
	_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_player.speed_scale = 1.0


## Walk-on: repeats the stretch of `clip` between two times (the strides of a walk).
func walk_on(clip: String, from: float, to: float, rate: float) -> void:
	perform(clip)
	_show_loop = Vector2(from, to)
	_player.speed_scale = rate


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
	if _skin_material != null:
		# He starts dry; the shine builds with the work he has done.
		_sweat = maxf(_sweat, fatigue)
		_skin_material.set_shader_parameter("sweat", clampf(0.05 + _sweat * 0.95, 0.0, 1.0))
	if _drip != null:
		_drip.emitting = _sweat > 0.6 and mode != Mode.SEATED


## Shows the recorded pose at `time` instead of the live one. Returns false when nothing was recorded.
func show_replay(time: float) -> bool:
	if _history.is_empty():
		return false
	var index := 0
	while index < _history.size() - 2 and float(_history[index + 1][0]) < time:
		index += 1
	var a: Array = _history[index]
	var b: Array = _history[mini(index + 1, _history.size() - 1)]
	var span := float(b[0]) - float(a[0])
	_replay = [a, b, clampf((time - float(a[0])) / span, 0.0, 1.0) if span > 0.0001 else 0.0]
	return true


func end_replay() -> void:
	_replay = []
	_foot_lock = [null, null]


func _process(delta: float) -> void:
	if not _replay.is_empty():
		var from: Transform3D = _replay[0][1]
		_model.transform = from.interpolate_with(_replay[1][1], float(_replay[2]))
		return
	_time += delta
	_delta = delta
	var before := _root
	_clinch = move_toward(_clinch, 1.0 if mode == Mode.CLINCH else 0.0, delta * 3.0)
	if mode == Mode.STANCE or mode == Mode.CLINCH:
		var goal := target_pos
		if mode == Mode.CLINCH and opponent != null:
			# Tied up: chest to chest, heads side by side.
			var gap := opponent.target_pos - target_pos
			if gap.length() > 0.05:
				var toward := gap.normalized()
				# hips stay apart, the lean of the clip brings the shoulders together, heads pass each other
				goal += toward * maxf(0.0, (gap.length() - 0.8) * 0.5) + Vector3(-toward.z, 0, toward.x) * 0.12
		elif opponent != null and opponent.mode != Mode.DOWN:
			# The simulation tracks each boxer as a point; bodies have depth. Stand them
			# far enough apart that a leaning, punching body does not pass into the other.
			var apart := target_pos - opponent.target_pos
			var gap := apart.length()
			# ...but a punch is thrown from in range: he steps in with it and back out after.
			_step_in = move_toward(_step_in, 0.0 if _punch.is_empty() else 1.0, delta * 5.0)
			if gap > 0.05 and gap < 1.9:
				goal += apart / gap * 0.5 * BODY_ROOM * clampf((1.9 - gap) / 0.8, 0.0, 1.0) * (1.0 - 1.6 * _step_in)
		goal = Vector3(clampf(goal.x, -ring_limit, ring_limit), goal.y, clampf(goal.z, -ring_limit, ring_limit))       # bodies stay inside the ropes
		_root = _root.lerp(goal, 1.0 - exp(-(6.0 if mode == Mode.CLINCH else 9.0) * delta))
	if delta > 0.0:
		_velocity = _velocity.lerp((_root - before) / delta, 1.0 - exp(-8.0 * delta))
	var want := face_point - _root
	want.y = 0.0
	if want.length() > 0.05 and mode != Mode.DOWN:
		_fwd = _fwd.lerp(want.normalized(), 1.0 - exp(-10.0 * delta)).normalized()

	_sway_vel += (-140.0 * _sway - 17.0 * _sway_vel) * delta
	_sway += _sway_vel * delta
	_sway = _sway.limit_length(0.3)
	_keep_apart(delta)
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
		Mode.SHOW:
			_play_base(_show_clip, 0.3)
			if _show_loop.y > 0.0 and (_player.current_animation_position >= _show_loop.y or _player.current_animation_position < _show_loop.x):
				_player.seek(_show_loop.x, true)


## Collision: whatever the clips do (lunges, lean, a stagger), chests and heads never
## pass through the other man. Uses where both bodies were last frame and eases each
## boxer back by half of any overlap.
func _keep_apart(delta: float) -> void:
	var want := Vector3.ZERO
	if opponent != null and mode == Mode.STANCE and opponent.mode != Mode.DOWN and _chest_world != Vector3.ZERO:
		for pair: Array in [[_chest_world, opponent._chest_world, CHEST_ROOM], [_head_world, opponent._head_world, HEAD_ROOM], [_chest_world, opponent._head_world, HEAD_ROOM + 0.06], [_head_world, opponent._chest_world, HEAD_ROOM + 0.06]]:
			var away: Vector3 = (pair[0] as Vector3) - (pair[1] as Vector3)
			away.y = 0.0
			var overlap := float(pair[2]) * _k - away.length()
			if overlap > 0.0 and away.length() > 0.01:
				var push := away.normalized() * overlap * 0.5
				if push.length() > want.length():
					want = push
	# _push already moved the body last frame, so what is measured is what is left over.
	_push = (_push + want).limit_length(0.3) if want != Vector3.ZERO else _push.lerp(Vector3.ZERO, 1.0 - exp(-4.0 * delta))


func _frame() -> Transform3D:
	var left := Vector3.UP.cross(_fwd).normalized()
	return Transform3D(Basis(left, Vector3.UP, _fwd), _root)


func _place_model() -> void:
	if _model == null:
		return
	var frame := _frame()
	_model.transform = Transform3D(frame.basis * Basis.from_scale(Vector3(_k * _build, _k, _k * _build)), frame.origin + _push - Vector3(0, _seat_drop + _floor * _k , 0))        # the light bounce on the balls of the feet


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
	# Footwork is not a clip. He holds his stance (the idle clip keeps the guard, the bounce
	# and the breathing) and the feet are walked underneath him one step at a time by
	# _lock_feet: plant, travel over it, pick the foot up and put it down ahead.
	if mode == Mode.CLINCH and _player.has_animation("clinch"):
		# Tied up: the supplied clinch clip (leaning in, working for a hold), each man
		# starting at his own point in it so the two are not mirror images.
		if _base_clip != "clinch":
			_play_base("clinch", 0.3)
			_player.seek(fposmod(_rhythm, 3.0), true)
		_player.speed_scale = 0.75
		return
	_player.speed_scale = 1.0
	# The stance itself is a clip made for this game: a boxer's bounce while he is fresh,
	# a flatter-footed, heavier stance once he is tired.
	var stance := str(_map.get("idle_tired", "")) if fatigue > 0.68 else str(_map.get("idle", ""))
	if not _player.has_animation(stance):
		stance = str(_map.get("idle_fallback", _map.get("idle", "")))
	_play_base(stance, 0.35)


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
	if not _replay.is_empty():
		var before: Array = _replay[0][2]
		var after: Array = _replay[1][2]
		var blend := float(_replay[2])
		for bone in before.size():
			_skel.set_bone_global_pose(bone, (before[bone] as Transform3D).interpolate_with(after[bone], blend))
		_track_points()
		return
	if _hips_scale != 1.0:
		# The clips move the hips for the first body's leg length; fit them to this one.
		var hips := _bone("Hips")
		_skel.set_bone_pose_position(hips, _skel.get_bone_pose_position(hips) * _hips_scale)
	if mode == Mode.STANCE:
		_apply_tiredness()
		_apply_sway()
		_aim_punch()
	if _clinch > 0.01:
		_hold_clinch()
	_raise = move_toward(_raise, 1.0 if raise_arm >= 0 else 0.0, _delta * 2.2)
	if _raise > 0.01:
		# The winner's arm, straight up (the referee holds the wrist).
		if raise_arm >= 0:
			_raise_side = raise_arm
		var name := "Left" if _raise_side == 0 else "Right"
		var upper := _bone(name + "Arm")
		var lower := _bone(name + "ForeArm")
		var hand := _bone(name + "Hand")
		var shoulder := _skel.get_bone_global_pose(upper).origin
		var elbow_now := _skel.get_bone_global_pose(lower).origin
		var reach := shoulder.distance_to(elbow_now) + elbow_now.distance_to(_skel.get_bone_global_pose(hand).origin)
		var target := shoulder + Vector3((0.1 if _raise_side == 0 else -0.1), 1.0, 0.03).normalized() * reach * 0.985
		var solved := _ik(shoulder, target, shoulder.distance_to(elbow_now), reach - shoulder.distance_to(elbow_now), Vector3(0.3 if _raise_side == 0 else -0.3, 0, -0.2))
		_turn_toward(upper, elbow_now, solved[0], _raise)
		_turn_toward(lower, _skel.get_bone_global_pose(hand).origin, _skel.get_bone_global_pose(lower).origin + ((solved[1] as Vector3) - (solved[0] as Vector3)), _raise)
		_wrist_world = _skel.global_transform * _skel.get_bone_global_pose(hand).origin
	if mode == Mode.STANCE or mode == Mode.CLINCH:
		_lock_feet()
	else:
		_foot_lock = [null, null]
		_foot_blend = [0.0, 0.0]
	_track_points()
	if recording and (_history.is_empty() or clock > float(_history[-1][0]) + 0.012):
		var poses: Array[Transform3D] = []
		poses.resize(_skel.get_bone_count())
		for bone in poses.size():
			poses[bone] = _skel.get_bone_global_pose(bone)
		_history.append([clock, _model.transform, poses])
		while float(_history[0][0]) < clock - HISTORY_SECONDS:
			_history.pop_front()


## Clinch: he leans in and wraps both arms round the other boxer's body.
func _hold_clinch() -> void:
	if opponent == null:
		return
	var lean := Basis(Vector3(1, 0, 0), (0.0 if _player.has_animation("clinch") else 0.3) * _clinch) * Basis(Vector3(0, 0, 1), sin(_time * 2.1) * 0.05 * _clinch)
	for part: Array in [["Spine", 0.5], ["Spine2", 0.5]]:
		var index := _bone(str(part[0]))
		var pose := _skel.get_bone_global_pose(index)
		_skel.set_bone_global_pose(index, Transform3D(Basis.IDENTITY.slerp(lean, float(part[1])) * pose.basis, pose.origin))
	var to_model := _skel.global_transform.affine_inverse()
	var their := opponent._frame().basis
	var chest := opponent._chest_world
	for side in 2:
		var name := "Left" if side == 0 else "Right"
		# My left arm goes round his right side, and the other way about.
		var out := their.x * (-0.24 if side == 0 else 0.24) * _k
		var target := to_model * (chest + out * 0.9 - their.z * 0.04 * _k + Vector3(0, (0.06 if side == 0 else -0.12) * _k, 0))
		var upper := _bone(name + "Arm")
		var lower := _bone(name + "ForeArm")
		var hand := _bone(name + "Hand")
		var shoulder := _skel.get_bone_global_pose(upper).origin
		var elbow_now := _skel.get_bone_global_pose(lower).origin
		var hand_now := _skel.get_bone_global_pose(hand).origin
		var pole := (elbow_now - shoulder) + Vector3((1.0 if side == 0 else -1.0) * 0.3, -0.1, 0.0)
		var solved := _ik(shoulder, target, shoulder.distance_to(elbow_now), elbow_now.distance_to(hand_now), pole)
		# With the clinch clip the arms are already working for a hold; the wrap only
		# finishes the job, and only once he has leaned in (no arms flung wide on the way).
		var wrap := smoothstep(0.5, 1.0, _clinch) * (0.5 if _player.has_animation("clinch") else 1.0)
		_turn_toward(upper, elbow_now, solved[0], wrap)
		var elbow_new := _skel.get_bone_global_pose(lower).origin
		var hand_after := _skel.get_bone_global_pose(hand).origin
		_turn_toward(lower, hand_after, elbow_new + ((solved[1] as Vector3) - (solved[0] as Vector3)), wrap)


## Keeps a planted foot where it was put down while the body travels over it, so the
## boots do not skate across the canvas. When the foot has been left too far behind it
## takes a quick shuffle step to catch up, as a boxer does.
func _lock_feet() -> void:
	var world := _skel.global_transform
	var to_model := world.affine_inverse()
	for side in 2:
		var name := "Left" if side == 0 else "Right"
		var foot := _bone(name + "Foot")
		var pose := _skel.get_bone_global_pose(foot)
		var animated := world * pose.origin
		var rest: Transform3D = _rest_g[P + name + "Foot"]
		# While he punches or is knocked back by one, the clip owns his feet: it steps and
		# drives off the back foot itself. Pinning the boots then stretched the back leg
		# out behind a lunge and made a hit man hinge backwards over his ankles.
		var planted := pose.origin.y < rest.origin.y + 0.06 and _punch.is_empty() and _react_left <= 0.0
		var target := animated
		if planted:
			if _foot_lock[side] == null:
				_foot_lock[side] = animated
			var lock: Vector3 = _foot_lock[side]
			lock.y = animated.y
			# Left behind by the travelling body: take a step. One foot at a time, and the
			# foot lands a little ahead of where the body is going, so the feet lead the
			# man instead of trailing out behind him in a wide split (which also bends
			# the ankle to an angle no ankle goes).
			var behind := Vector2(lock.x - animated.x, lock.z - animated.z).length()
			var other_stepping := float(_foot_blend[1 - side]) > 0.0
			# The foot on the side he is going to moves first, as a boxer is taught:
			# going left, left foot then right; going forward, front foot then back.
			var travel := Vector3(_velocity.x, 0.0, _velocity.z)
			var my_lead := (animated - _root).dot(travel)
			var other_lead := (_foot_home[1 - side] - _root).dot(travel)
			var other_waiting := _foot_behind[1 - side] > 0.13 * _k and other_lead > my_lead + 0.01
			_foot_home[side] = animated
			_foot_behind[side] = behind
			if behind > 0.3 * _k or (behind > 0.13 * _k and not other_stepping and not other_waiting):
				var lead := travel.limit_length(1.25) * 0.15
				var landing := animated + lead
				_foot_slip[side] = lock - landing
				_foot_blend[side] = FOOT_BLEND
				lock = landing
				_foot_lock[side] = lock
			target = lock
		elif _foot_lock[side] != null:
			_foot_slip[side] = (_foot_lock[side] as Vector3) - animated
			(_foot_slip[side] as Vector3).y = 0.0
			_foot_slip[side] = Vector3((_foot_slip[side] as Vector3).x, 0.0, (_foot_slip[side] as Vector3).z)
			_foot_blend[side] = FOOT_BLEND
			_foot_lock[side] = null
		var blending := float(_foot_blend[side]) > 0.0
		if float(_foot_blend[side]) > 0.0:
			var left := float(_foot_blend[side]) / FOOT_BLEND
			target += (_foot_slip[side] as Vector3) * smoothstep(0.0, 1.0, left)
			if planted:
				target.y += sin(left * PI) * 0.05 * _k
			_foot_blend[side] = float(_foot_blend[side]) - _delta
		var shown := target if not Game.has_arg("nofootlock") else animated
		if planted and _foot_seen[side] != null and not blending:
			foot_slide += Vector2(shown.x - (_foot_seen[side] as Vector3).x, shown.z - (_foot_seen[side] as Vector3).z).length()
			foot_planted_time += _delta
		_foot_seen[side] = shown if planted and not blending else null
		if target.distance_to(animated) < 0.004 or Game.has_arg("nofootlock"):
			continue
		var upper := _bone(name + "UpLeg")
		var lower := _bone(name + "Leg")
		var hip := _skel.get_bone_global_pose(upper).origin
		var knee_now := _skel.get_bone_global_pose(lower).origin
		var solved := _ik(hip, to_model * target, hip.distance_to(knee_now), knee_now.distance_to(pose.origin), knee_now - hip)
		_turn_toward(upper, knee_now, solved[0], 1.0)
		var knee_new := _skel.get_bone_global_pose(lower).origin
		_turn_toward(lower, _skel.get_bone_global_pose(foot).origin, solved[1], 1.0)
		# The boot keeps the angle the clip gave it.
		var carried := _skel.get_bone_global_pose(foot)
		_skel.set_bone_global_pose(foot, Transform3D(Basis(pose.basis.get_rotation_quaternion().slerp(carried.basis.get_rotation_quaternion(), 0.35)).scaled(pose.basis.get_scale()), carried.origin))


func _bone(short_name: String) -> int:
	return _skel.find_bone(P + short_name)


## How wet he is, 0..1.
func sweat_level() -> float:
	return _sweat


## Sweat flying off his head when a punch lands, thrown the way the punch was going.
func sweat_spray(direction: Vector3, strength: float) -> void:
	var spray := _droplets(int(4.0 + 16.0 * strength * _sweat), 0.45)
	spray.one_shot = true
	spray.explosiveness = 0.95
	spray.direction = (direction.normalized() + Vector3(0, 0.35, 0)).normalized()
	spray.spread = 38.0
	spray.initial_velocity_min = 1.5
	spray.initial_velocity_max = 2.5 + 2.5 * strength
	add_child(spray)
	spray.global_position = _head_world
	spray.emitting = true
	get_tree().create_timer(1.2).timeout.connect(spray.queue_free)


func _droplets(count: int, lifetime: float) -> CPUParticles3D:
	if _drop_mesh == null:
		_drop_mesh = SphereMesh.new()
		_drop_mesh.radius = 0.0022
		_drop_mesh.height = 0.007
		_drop_mesh.radial_segments = 4
		_drop_mesh.rings = 2
		var water := StandardMaterial3D.new()
		water.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		water.albedo_color = Color(0.92, 0.95, 1.0, 0.5)
		_drop_mesh.material = water
	var drops := CPUParticles3D.new()
	drops.mesh = _drop_mesh
	drops.amount = maxi(count, 1)
	drops.lifetime = lifetime
	drops.gravity = Vector3(0, -9.8, 0)
	drops.local_coords = false
	drops.scale_amount_min = 0.6
	drops.scale_amount_max = 1.2
	return drops


## A tired boxer: heaving chest, head sinking, hands dropping from the guard.
func _apply_tiredness() -> void:
	var tired := smoothstep(0.35, 0.95, fatigue)
	if tired <= 0.01:
		return
	var heave := sin(_time * (5.0 + 3.0 * tired)) * 0.035 * tired
	for part: Array in [["Spine1", heave + 0.07 * tired], ["Neck", 0.08 * tired - heave * 0.5]]:
		var index := _bone(str(part[0]))
		var pose := _skel.get_bone_global_pose(index)
		_skel.set_bone_global_pose(index, Transform3D(Basis(Vector3(1, 0, 0), float(part[1])) * pose.basis, pose.origin))
	if _punch.is_empty() and _react_left <= 0.0:
		for side: String in ["Left", "Right"]:
			var arm := _bone(side + "Arm")
			var pose := _skel.get_bone_global_pose(arm)
			_skel.set_bone_global_pose(arm, Transform3D(Basis(Vector3(1, 0, 0), 0.3 * tired) * pose.basis, pose.origin))


## Leans the upper body with the hit-reaction spring, and wobbles when hurt.
func _apply_sway() -> void:
	var wobble := 1.0 if hurt else 0.0
	# A boxer is never a statue: while he waits he rolls his shoulders and moves his head
	# off the line, each man on his own rhythm.
	var alive := 1.0 if mode == Mode.STANCE and _punch.is_empty() and _react_left <= 0.0 else 0.0
	_alive = lerpf(_alive, alive, 0.08)
	var side_lean := _sway.x + sin(_time * 2.3) * 0.07 * wobble + (sin(_time * 1.9 + _rhythm) * 0.045 + sin(_time * 3.1 + _rhythm * 2.0) * 0.02) * _alive
	var back_lean := _sway.z + sin(_time * 1.3 + _rhythm * 1.7) * 0.025 * _alive
	if absf(side_lean) < 0.002 and absf(back_lean) < 0.002 and absf(_sway.y) < 0.002:
		return
	var turn := Basis(Vector3(0, 0, 1), -side_lean * 0.9) * Basis(Vector3(1, 0, 0), -back_lean * 0.9)
	var hips := _bone("Hips")
	var hips_pose := _skel.get_bone_global_pose(hips)
	hips_pose.origin.y += _sway.y * 0.5 / _k
	hips_pose.origin.x += _sway.x * 0.25 / _k
	_skel.set_bone_global_pose(hips, hips_pose)
	for part: Array in [["Spine", 0.15], ["Spine2", 0.3], ["Neck", 0.6]]:      # mostly the head and shoulders, not a hinge at the waist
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


# --- Injuries -----------------------------------------------------------------

## Which version of each mark this boxer gets: `fight_seed` picks tonight's bruises and
## cuts, `career_seed` fixes where his scars sit for good.
func set_injury_look(fight_seed: int, career_seed: int) -> void:
	if _skin_material == null:
		return
	var tonight := RandomNumberGenerator.new()
	tonight.seed = fight_seed * 7919 + 13
	var career := RandomNumberGenerator.new()
	career.seed = career_seed
	var bruises := PackedInt32Array()
	var wounds := PackedInt32Array()
	var scars := PackedInt32Array()
	for place in 10:
		bruises.append(tonight.randi() % 3)
	for place in 7:
		wounds.append(tonight.randi() % 3)
		scars.append(career.randi() % 3)
	_skin_material.set_shader_parameter("bruise_variant", bruises)
	_skin_material.set_shader_parameter("wound_variant", wounds)
	_skin_material.set_shader_parameter("scar_variant", scars)


## view = InjuryRecord.view_of(...) (bruise, wound, blood, swell per place);
## scars = {place: 0..3}, the permanent ones he walked in with.
func set_injuries(view: Dictionary, scars: Dictionary) -> void:
	injuries = view
	if _mesh == null:
		return
	var swell: Dictionary = view.get("swell", {})
	for shape_name: String in ["swell_L", "swell_R", "swell_cheek_L", "swell_cheek_R", "swell_nose", "swell_lip"]:
		var place := shape_name.trim_prefix("swell_")
		if place == "L" or place == "R":
			place = "eye_" + place
		var shape := _mesh.find_blend_shape_by_name(shape_name)
		if shape >= 0:
			_mesh.set_blend_shape_value(shape, clampf(float(swell.get(place, 0.0)), 0.0, 1.0))
	if _skin_material == null:
		return
	var bruise := PackedFloat32Array([0.0])
	for place: String in InjuryRecord.BRUISE_PLACES:
		bruise.append(float((view.get("bruise", {}) as Dictionary).get(place, 0.0)))
	var wound := PackedFloat32Array([0.0])
	var blood := PackedFloat32Array([0.0])
	var scar := PackedFloat32Array([0.0])
	for place: String in InjuryRecord.WOUND_PLACES:
		wound.append(float((view.get("wound", {}) as Dictionary).get(place, 0.0)))
		blood.append(float((view.get("blood", {}) as Dictionary).get(place, 0.0)))
		scar.append(float(scars.get(place, 0.0)))
	_skin_material.set_shader_parameter("bruise", bruise)
	_skin_material.set_shader_parameter("wound", wound)
	_skin_material.set_shader_parameter("blood", blood)
	_skin_material.set_shader_parameter("scar", scar)
