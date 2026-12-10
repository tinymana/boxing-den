class_name RingBuilder
extends RefCounted
## Builds the PLACEHOLDER ring and arena from primitive shapes: canvas, apron,
## posts, ropes, corner pads, stools, a lighting truss, raked stands with a
## crowd of simple figures under a red wash, and an LED ribbon round the house.
## To be replaced by Blender assets.

const PLATFORM_HEIGHT := 0.0   # the canvas sits at y = 0 so sim metres map 1:1
## Sponsor boards (assets/ads): the studio's own games and invented boxing-world brands.
const SPONSORS := ["capy_kart", "siege_infinity", "battle_mage", "arena_50", "mutant_city", "gamblers_league", "greyhound_owners_club", "friday_night_dynasty", "southpaw_tires", "daily_count", "mutant_city_skyline"]
const RIBBON_ADS := ["ribbon_arena_50", "ribbon_mutant_city", "ribbon_gamblers_league", "ribbon_greyhound_owners_club"]
const FLOOR_CLEAR := 7.4       # half-width of the clear floor round the ring (to the crowd barrier)
const CROWD_SHADER := """
shader_type spatial;
// One spectator. UV.x marks the part (clothes, trousers, skin, hair); the batch gives each
// person a clothes colour (COLOR) and a skin tone plus a sway phase (INSTANCE_CUSTOM).
// excite: 0 = watching quietly, 1 = on their feet (set by the fight scene on big moments).
uniform float excite = 0.0;
varying vec3 tone;
varying float phase;
void vertex() {
	tone = INSTANCE_CUSTOM.rgb;
	phase = INSTANCE_CUSTOM.a;
	// Every seat holds three figures: one sitting quietly and the two ends of a clap or
	// cheer taken from motion capture. Only one is drawn at a time (COLOR.a says which
	// this is); flipping between the two ends is what makes the crowd clap.
	float keen = step(phase, excite * 1.15 + 0.06);            // the keenest react first; a few never sit still
	float beat = step(0.5, fract(TIME * (1.5 + phase * 1.3) + phase * 9.0));
	float role = COLOR.a;
	float on = role > 0.75 ? 1.0 - keen : (role > 0.25 ? keen * (1.0 - beat) : keen * beat);
	float up = smoothstep(0.4, 1.3, VERTEX.y);
	VERTEX.x += sin(TIME * (1.1 + phase) + phase * 40.0) * 0.02 * up;
	VERTEX *= on;
}
void fragment() {
	vec3 c = COLOR.rgb;
	if (UV.x > 0.75) { c = mix(vec3(0.04, 0.03, 0.03), vec3(0.3, 0.2, 0.1), step(0.8, phase)); }
	else if (UV.x > 0.4) { c = tone; }
	else if (UV.x > 0.2) { c = mix(vec3(0.05, 0.06, 0.09), COLOR.rgb * 0.4, 0.3); }
	ALBEDO = c;
	ROUGHNESS = 0.9;
}
"""


const NEAR_PEOPLE := 650          # how many of the nearest seats hold real people
const PEOPLE_SHADER := """
shader_type spatial;
// A real spectator, frozen in one pose. INSTANCE_CUSTOM.r says which of the seat's three
// poses this is (1 quiet, 0.5 and 0 the two ends of his clap or cheer), .g how keen he is.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform float excite = 0.0;
void vertex() {
	float role = INSTANCE_CUSTOM.r;
	float phase = INSTANCE_CUSTOM.g;
	float keen = step(phase, excite * 1.15 + 0.06);
	float beat = step(0.5, fract(TIME * (1.4 + phase * 1.2) + phase * 9.0));
	float on = role > 0.75 ? 1.0 - keen : (role > 0.25 ? keen * (1.0 - beat) : keen * beat);
	VERTEX *= on;
}
void fragment() {
	ALBEDO = texture(albedo_tex, UV).rgb;
	ROUGHNESS = 0.85;
}
"""


static func build(parent: Node3D, ring_half: float, low_fx: bool = false) -> Dictionary:
	var half := ring_half + 0.45            # canvas edge (ropes sit at ring_half + 0.15)
	var rope_at := ring_half + 0.15
	var info := {"rope_at": rope_at, "corners": []}

	# Canvas and apron.
	var canvas := _box(parent, Vector3(half * 2.0, 0.12, half * 2.0), Vector3(0, -0.06, 0), _mat(Color("#7f8ba6"), 0.9))
	canvas.name = "Canvas"
	_box(parent, Vector3(half * 2.0 + 0.04, 1.0, half * 2.0 + 0.04), Vector3(0, -0.62, 0), _mat(Color("#0b0b0c"), 0.6))
	# Printed on the canvas: the game's logo in the centre, the studio's mark in each corner.
	_print(parent, "res://assets/art/logo_boxing_den.png", Vector3(0, 0.004, 0.1), Vector2(3.9, 1.3), 0.0)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		_print(parent, "res://assets/art/tiny_mana_mark.png", Vector3(corner.x * (half - 1.25), 0.004, corner.y * (half - 0.75)), Vector2(1.5, 0.39), 0.0)

	# Posts, corner pads, ropes.
	var post_mat := _mat(Color("#b9bcc2"), 0.3, 0.9)
	var pad_colors := [Color("#6e1414"), Color("#e8e2d0"), Color("#16161a"), Color("#e8e2d0")]
	var corners := [Vector3(-rope_at, 0, -rope_at), Vector3(rope_at, 0, -rope_at), Vector3(rope_at, 0, rope_at), Vector3(-rope_at, 0, rope_at)]
	for n in 4:
		var c: Vector3 = corners[n]
		var post := MeshInstance3D.new()
		var post_mesh := CylinderMesh.new()
		post_mesh.top_radius = 0.06
		post_mesh.bottom_radius = 0.06
		post_mesh.height = 1.5
		post.mesh = post_mesh
		post.material_override = post_mat
		post.position = c + Vector3(0, 0.75, 0)
		parent.add_child(post)
		var inward := (-c).normalized()
		var pad := _box(parent, Vector3(0.34, 1.0, 0.12), c + inward * 0.12 + Vector3(0, 0.85, 0), _mat(pad_colors[n], 0.55))
		pad.look_at_from_position(pad.position, pad.position + inward, Vector3.UP)
		info["corners"].append(c)
	var rope_colors := [Color("#c2201c"), Color("#e8e2d0"), Color("#e8e2d0"), Color("#1b3a8a")]
	for level in 4:
		var y := 0.45 + 0.3 * float(level)
		var rope_mat := _mat(rope_colors[level], 0.6)
		for n in 4:
			var a: Vector3 = corners[n]
			var b: Vector3 = corners[(n + 1) % 4]
			var rope := MeshInstance3D.new()
			var rope_mesh := CylinderMesh.new()
			rope_mesh.top_radius = 0.016
			rope_mesh.bottom_radius = 0.016
			rope_mesh.height = a.distance_to(b)
			rope_mesh.radial_segments = 10
			rope.mesh = rope_mesh
			rope.material_override = rope_mat
			rope.position = (a + b) * 0.5 + Vector3(0, y, 0)
			rope.rotation = Vector3(0, 0, PI * 0.5) if absf(a.z - b.z) < 0.01 else Vector3(PI * 0.5, 0, 0)
			parent.add_child(rope)

	# Physics: the canvas and four invisible walls at the ropes, so a knocked-down
	# boxer's ragdoll lands on the canvas and stays in the ring.
	var body := StaticBody3D.new()
	body.name = "RingPhysics"
	parent.add_child(body)
	var solids := [
		[Vector3(half * 2.0, 1.0, half * 2.0), Vector3(0, -0.5, 0)],
		[Vector3(half * 2.0, 2.4, 0.3), Vector3(0, 1.2, rope_at + 0.15)],
		[Vector3(half * 2.0, 2.4, 0.3), Vector3(0, 1.2, -rope_at - 0.15)],
		[Vector3(0.3, 2.4, half * 2.0), Vector3(rope_at + 0.15, 1.2, 0)],
		[Vector3(0.3, 2.4, half * 2.0), Vector3(-rope_at - 0.15, 1.2, 0)],
	]
	for solid: Array in solids:
		var collider := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = solid[0]
		collider.shape = box_shape
		collider.position = solid[1]
		body.add_child(collider)

	_branding(parent, half)
	info["crowd_material"] = _house(parent, low_fx)
	# The ring announcer: in the ring for the introductions and the result, out of it for the fight.
	var announcer := PersonRig.new()
	parent.add_child(announcer)
	if announcer.setup("tuxedo", 1.78):
		announcer.hold_mic = true
		announcer.stand_at(Vector3(-1.9, 0, -0.35), Vector3(0.35, 0, 1))
		info["announcer"] = announcer
	else:
		announcer.queue_free()
		info["announcer"] = _prop(parent, "singer", Vector3(-1.9, 0, -0.35), 1.8, Vector3(0.35, 0, 1))

	# Lighting rig: four warm spots over the ring, a cool rim, and a dim fill.
	var spot_positions := [Vector3(-3.2, 7.5, -3.2), Vector3(3.2, 7.5, -3.2), Vector3(3.2, 7.5, 3.2), Vector3(-3.2, 7.5, 3.2)]
	for pos: Vector3 in spot_positions:
		var spot := SpotLight3D.new()
		spot.position = pos
		spot.light_color = Color(1.0, 0.93, 0.82)
		spot.light_energy = 4.8
		spot.spot_range = 16.0
		spot.spot_angle = 34.0
		spot.spot_attenuation = 0.9
		spot.shadow_enabled = not low_fx
		spot.light_volumetric_fog_energy = 0.6
		parent.add_child(spot)
		spot.look_at(Vector3(pos.x * 0.15, 0.9, pos.z * 0.15), Vector3.UP)
	var top := SpotLight3D.new()
	top.position = Vector3(0, 9.0, 0)
	top.rotation_degrees = Vector3(-90, 0, 0)
	top.light_energy = 2.5
	top.spot_range = 14.0
	top.spot_angle = 30.0
	top.light_color = Color(1.0, 0.96, 0.9)
	top.shadow_enabled = true
	parent.add_child(top)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#040102")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#4a4340")
	env.ambient_light_energy = 0.55
	# Haze: the far stands fade into the dark of the house.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color("#12040a")
	env.fog_depth_begin = 17.0
	env.fog_depth_end = 70.0
	env.fog_density = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	env.glow_enabled = not low_fx
	env.glow_intensity = 0.7
	env.glow_bloom = 0.12
	env.volumetric_fog_enabled = not low_fx
	env.volumetric_fog_density = 0.004
	env.volumetric_fog_albedo = Color(0.9, 0.85, 0.78)
	env.ssao_enabled = not low_fx
	var world := WorldEnvironment.new()
	world.environment = env
	parent.add_child(world)
	return info


## Ring branding: the game's own name on the canvas and the apron skirt.
static func _branding(parent: Node3D, half: float) -> void:
	var font := load("res://assets/fonts/barlow-condensed-latin-800-italic.woff2") as Font
	var sponsor := 0
	for side in 4:
		var turn := float(side) * PI * 0.5
		var out := Vector3(sin(turn), 0, cos(turn))
		var along := Vector3(cos(turn), 0, -sin(turn))
		if _board(parent, "boxing_den_board", out * (half + 0.035) + Vector3(0, -0.5, 0), 0.92, out, false) == null:
			var skirt := _text(parent, "BOXING DEN", font, 0.75, Color("#d9b45a"))
			skirt.position = out * (half + 0.03) + Vector3(0, -0.5, 0)
			skirt.rotation = Vector3(0, turn, 0)
		# a sponsor either side of the logo
		for shift: float in [-2.45, 2.45]:
			_board(parent, str(SPONSORS[sponsor % SPONSORS.size()]), out * (half + 0.035) + along * shift + Vector3(0, -0.5, 0), 0.56, out, false)
			sponsor += 1


## Artwork printed flat on the canvas, reading upright from the main camera side (+Z).
static func _print(parent: Node3D, texture_path: String, at: Vector3, size: Vector2, turn_degrees: float) -> void:
	var quad := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = size
	quad.mesh = plane
	var material := StandardMaterial3D.new()
	material.albedo_texture = load(texture_path) as Texture2D
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.9
	material.albedo_color = Color(0.82, 0.82, 0.82)
	quad.material_override = material
	quad.position = at
	quad.rotation_degrees = Vector3(0, turn_degrees, 0)
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(quad)


## A supplied model from assets/models/ringside, stood at `at`, scaled to `height` metres
## and turned to face along `facing`. Returns null if the file is not there.
static func _prop(parent: Node3D, model: String, at: Vector3, height: float, facing: Vector3) -> Node3D:
	var path := "res://assets/models/ringside/%s.glb" % model
	if not ResourceLoader.exists(path):
		return null
	var node := (load(path) as PackedScene).instantiate() as Node3D
	parent.add_child(node)
	var tall := 1.0
	for mesh in node.find_children("*", "MeshInstance3D", true, false):
		tall = maxf((mesh as MeshInstance3D).get_aabb().size.y, 0.01)
	node.scale = Vector3.ONE * (height / tall)
	node.position = at
	node.rotation = Vector3(0, atan2(facing.x, facing.z), 0)
	return node


## A sponsor board from assets/ads: `height` metres tall, as wide as the artwork needs (never
## stretched), centred at `at` and facing along `facing`. Returns null if the file is missing.
static func _board(parent: Node3D, ad: String, at: Vector3, height: float, facing: Vector3, lit_screen: bool, brightness: float = 1.0) -> MeshInstance3D:
	var path := "res://assets/ads/%s.jpg" % ad
	if not ResourceLoader.exists(path):
		return null
	var texture := load(path) as Texture2D
	var board := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(height * float(texture.get_width()) / float(texture.get_height()), height)
	board.mesh = quad
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.albedo_color = Color(brightness, brightness, brightness)
	material.roughness = 0.7
	if lit_screen:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED       # an LED screen makes its own light
	board.material_override = material
	board.position = at
	board.rotation = Vector3(0, atan2(facing.x, facing.z), 0)
	board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(board)
	return board


static func _text(parent: Node3D, text: String, font: Font, height: float, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = font
	label.font_size = 160
	label.pixel_size = height / 160.0
	label.modulate = color
	label.outline_size = 0
	label.shaded = true
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	parent.add_child(label)
	return label


## The house: floor, raked stands, a few thousand simple spectators, a
## lighting truss over the ring and an LED ribbon round the top of the stands.
static func _house(parent: Node3D, low_fx: bool) -> ShaderMaterial:
	var floor_y := -1.17
	_box(parent, Vector3(70, 0.1, 70), Vector3(0, floor_y - 0.05, 0), _mat(Color("#070506"), 0.9))
	_box(parent, Vector3(FLOOR_CLEAR * 2.0, 0.02, FLOOR_CLEAR * 2.0), Vector3(0, floor_y + 0.005, 0), _mat(Color("#23262d"), 0.85))
	var first_tier := 12.5
	var last_row := 29.0
	var row_step := 0.85
	var rise := 0.42
	var stand_height := (last_row - first_tier) / row_step * rise
	var stand := MeshInstance3D.new()
	var slope := CylinderMesh.new()
	slope.bottom_radius = first_tier - 0.4
	slope.top_radius = last_row + 0.4
	slope.height = stand_height
	slope.radial_segments = 48
	slope.cap_top = false
	slope.cap_bottom = false
	stand.mesh = slope
	var stand_mat := _mat(Color("#0c090a"), 0.95)
	stand_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	stand.material_override = stand_mat
	stand.position = Vector3(0, floor_y + stand_height * 0.5 - 0.45, 0)
	parent.add_child(stand)

	# Spectators: a body and a head each, drawn as two batches.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var seats: Array[Transform3D] = []
	var staff: Array[Transform3D] = []
	# Floor seats: three straight rows on each side, behind the barrier. The square of
	# floor between the barrier and the ring stays clear for the working people.
	for side in 4:
		var turn := float(side) * PI * 0.5
		var out := Vector3(sin(turn), 0, cos(turn))
		var along := Vector3(cos(turn), 0, -sin(turn))
		for row in 3:
			var depth := FLOOR_CLEAR + 0.55 + float(row) * 0.85
			var span := depth - 0.3
			var n := -span
			while n <= span:
				var at := out * depth + along * n + Vector3(0, floor_y, 0)
				n += 0.62 if not low_fx else 0.75
				if at.length() > first_tier - 0.8 or rng.randf() < 0.05 or _in_aisle(at):
					continue
				seats.append(Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.z) + rng.randf_range(-0.2, 0.2)).scaled(Vector3(1, rng.randf_range(0.9, 1.12), 1)), at))
	var radius := first_tier
	while radius <= last_row:
		var seat_y := floor_y + maxf(0.0, (radius - first_tier) / row_step + 1.0) * rise
		var count := int(TAU * radius / (0.62 if not low_fx else 0.75))
		var offset := rng.randf() * TAU
		for n in count:
			if rng.randf() < 0.06:
				continue       # empty seat
			var angle := offset + TAU * float(n) / float(count)
			var at := Vector3(cos(angle) * radius, seat_y, sin(angle) * radius)
			var clear := not _in_aisle(at)
			for platform in BroadcastCamera.PLATFORMS:
				if Vector2(at.x - platform.x, at.z - platform.z).length() < 1.6:
					clear = false
			if not clear:
				continue
			var facing := Basis(Vector3.UP, -angle - PI * 0.5 + rng.randf_range(-0.25, 0.25))
			seats.append(Transform3D(facing.scaled(Vector3(1, rng.randf_range(0.9, 1.12), 1)), at))
		radius += row_step
	staff = _ringside(parent, floor_y, first_tier)
	if Game.has_arg("nocrowd"):
		seats.clear()       # developer switch: quicker test renders
	# Blender-built spectators (blender/build_crowd.py), drawn in batches.
	# Per person: clothes colour (instance colour), skin tone and a sway phase (custom data).
	var crowd_scene := (load("res://assets/models/crowd.glb") as PackedScene).instantiate()
	var poses: Array[Mesh] = []
	var pose_nodes := crowd_scene.find_children("*", "MeshInstance3D", true, false)
	pose_nodes.sort_custom(func(a: Node, b: Node) -> bool: return int(str(a.name).get_slice("_", 1)) < int(str(b.name).get_slice("_", 1)))
	for node in pose_nodes:
		poses.append((node as MeshInstance3D).mesh)
	crowd_scene.free()
	var crowd_shader := Shader.new()
	crowd_shader.code = CROWD_SHADER
	var crowd_mat := ShaderMaterial.new()
	crowd_mat.shader = crowd_shader
	var shirts := [Color("#1d1d22"), Color("#2a2326"), Color("#3a1a1c"), Color("#22262e"), Color("#4a4640"), Color("#77726b"), Color("#5a1f22"), Color("#15161a"), Color("#9a958f"), Color("#27303f"), Color("#b9b2a6")]
	var skins := [Color("#d2a37f"), Color("#b98562"), Color("#8a5c40"), Color("#5c3b28"), Color("#e0b999")]
	# Mesh order from the file: two quiet poses, then pairs (two ends of each movement).
	var pairs := maxi((poses.size() - 2) / 2, 0)
	var groups: Array = []
	for pose in poses.size():
		groups.append([])
	# The nearest seats (and the commentators) are real people (blender/build_crowd_people.py);
	# the simple figures fill the house behind them, where the camera never sees detail.
	var near: Array[Transform3D] = []
	if ResourceLoader.exists("res://assets/models/crowd_people.glb") and not low_fx:
		seats.sort_custom(func(a: Transform3D, b: Transform3D) -> bool: return a.origin.length_squared() < b.origin.length_squared())
		var count := mini(seats.size(), NEAR_PEOPLE)
		near.assign(seats.slice(0, count))
		seats.assign(seats.slice(count))
		near.append_array(staff)
		staff.clear()
		crowd_mat.set_meta("others", _near_crowd(parent, near, rng))
	for seat in seats + staff:
		var is_staff: bool = seat in staff
		var shirt: Color = Color("#14161c") if is_staff else shirts[rng.randi() % shirts.size()]
		var tone: Color = skins[rng.randi() % skins.size()]
		var keenness := 2.0 if is_staff else rng.randf()        # commentators and judges stay seated
		var data := Color(tone.r, tone.g, tone.b, keenness)
		(groups[0 if is_staff or rng.randf() < 0.7 else 1] as Array).append([seat, Color(shirt.r, shirt.g, shirt.b, 1.0), data])
		if pairs > 0 and not is_staff:
			var pair := rng.randi() % pairs
			(groups[2 + pair * 2] as Array).append([seat, Color(shirt.r, shirt.g, shirt.b, 0.5), data])
			(groups[3 + pair * 2] as Array).append([seat, Color(shirt.r, shirt.g, shirt.b, 0.0), data])
	for pose in poses.size():
		var members: Array = groups[pose]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.use_custom_data = true
		batch.mesh = poses[pose]
		batch.instance_count = members.size()
		for n in members.size():
			batch.set_instance_transform(n, members[n][0])
			batch.set_instance_color(n, members[n][1])
			batch.set_instance_custom_data(n, members[n][2])
		var people := MultiMeshInstance3D.new()
		people.name = "Crowd%d" % pose
		people.multimesh = batch
		people.material_override = crowd_mat
		people.layers = 2
		people.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(people)
	# The house wash only lights the crowd (layer 2), never the ring.
	for wash: Array in [[Vector3(-55, -40, 0), Color("#ff3b30"), 0.5], [Vector3(-40, 150, 0), Color("#ff6a4a"), 0.28], [Vector3(-60, 60, 0), Color("#5a6cff"), 0.2]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = wash[0]
		light.light_color = wash[1]
		light.light_energy = wash[2]
		light.light_cull_mask = 2
		light.shadow_enabled = false
		parent.add_child(light)

	# Lighting truss over the ring.
	var truss_mat := _mat(Color("#101012"), 0.5, 0.8)
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp_mat.albedo_color = Color(1.0, 0.95, 0.85)
	for side in 4:
		var turn := float(side) * PI * 0.5
		var out := Vector3(sin(turn), 0, cos(turn))
		var along := Vector3(cos(turn), 0, -sin(turn))
		var beam := _box(parent, Vector3(8.4, 0.3, 0.3), out * 4.0 + Vector3(0, 7.9, 0), truss_mat)
		beam.rotation = Vector3(0, turn, 0)
		for n in 5:
			var lamp := _box(parent, Vector3(0.5, 0.08, 0.3), out * 4.0 + along * (float(n) - 2.0) * 1.6 + Vector3(0, 7.72, 0), lamp_mat)
			lamp.rotation = Vector3(0, turn, 0)

	# LED ribbon round the top of the stands.
	var ribbon := MeshInstance3D.new()
	var band := CylinderMesh.new()
	band.top_radius = last_row + 1.2
	band.bottom_radius = last_row + 1.2
	band.height = 1.5
	band.radial_segments = 48
	band.cap_top = false
	band.cap_bottom = false
	ribbon.mesh = band
	var band_mat := StandardMaterial3D.new()
	band_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	band_mat.albedo_color = Color("#3a0709")
	band_mat.cull_mode = BaseMaterial3D.CULL_FRONT
	ribbon.material_override = band_mat
	var ribbon_y := floor_y + stand_height + 1.6
	ribbon.position = Vector3(0, ribbon_y, 0)
	parent.add_child(ribbon)
	var font := load("res://assets/fonts/barlow-condensed-latin-800-italic.woff2") as Font
	for n in 12:
		var angle := TAU * float(n) / 12.0
		var inward := -Vector3(sin(angle), 0, cos(angle))
		var strip := str(RIBBON_ADS[n % RIBBON_ADS.size()])
		if _board(parent, strip, -inward * (last_row + 1.05) + Vector3(0, ribbon_y, 0), 1.22, inward, true, 0.75) == null:
			var sign_text := _text(parent, "BOXING DEN" if n % 2 == 0 else "CHAMPIONS ARE BUILT", font, 1.1, Color("#ffcf6a"))
			sign_text.shaded = false
			sign_text.position = -inward * (last_row + 1.1) + Vector3(0, ribbon_y, 0)
			sign_text.rotation = Vector3(0, angle + PI, 0)
	return crowd_mat


## True for seats that would block the walk-on aisle and tunnel on the far (-Z) side.
static func _in_aisle(at: Vector3) -> bool:
	return absf(at.x) < 2.3 and at.z < -FLOOR_CLEAR + 0.2 and at.z > -20.5


## Real spectators in the near seats: per person five frozen poses (quiet, two ends of a
## clap, two ends of getting to his feet); each seat holds three and the shader shows one.
## Returns the materials, so the fight can drive their excitement like the rest of the house.
static func _near_crowd(parent: Node3D, seats: Array[Transform3D], rng: RandomNumberGenerator) -> Array:
	var scene := (load("res://assets/models/crowd_people.glb") as PackedScene).instantiate()
	var by_person := {}                 # id -> {pose: mesh}
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var parts := str(node.name).trim_prefix("fan_")
		for pose: String in ["calm", "clap_a", "clap_b", "up_a", "up_b"]:
			if parts.ends_with("_" + pose):
				var id := parts.trim_suffix("_" + pose)
				if not by_person.has(id):
					by_person[id] = {}
				by_person[id][pose] = (node as MeshInstance3D).mesh
	scene.free()
	var shader := Shader.new()
	shader.code = PEOPLE_SHADER
	var ids := by_person.keys()
	var groups := {}                    # "id/pose" -> [[transform, role, keenness]]
	for seat in seats:
		var id: String = ids[rng.randi() % ids.size()]
		var keen := rng.randf()
		var pair := "clap" if rng.randf() < 0.55 else "up"
		for entry: Array in [["calm", 1.0], [pair + "_a", 0.5], [pair + "_b", 0.0]]:
			var key := id + "/" + str(entry[0])
			if not groups.has(key):
				groups[key] = []
			(groups[key] as Array).append([seat, float(entry[1]), keen])
	var materials: Array = []
	var per_person := {}
	for key: String in groups:
		var id := key.get_slice("/", 0)
		var mesh: Mesh = by_person[id].get(key.get_slice("/", 1))
		if mesh == null:
			continue
		if not per_person.has(id):
			var material := ShaderMaterial.new()
			material.shader = shader
			var source := mesh.surface_get_material(0) as BaseMaterial3D
			if source != null:
				material.set_shader_parameter("albedo_tex", source.albedo_texture)
			per_person[id] = material
			materials.append(material)
		var members: Array = groups[key]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_custom_data = true
		batch.mesh = mesh
		batch.instance_count = members.size()
		for n in members.size():
			var seat: Transform3D = members[n][0]
			# these people were made facing the other way from the simple figures, at life size
			batch.set_instance_transform(n, Transform3D(seat.basis.orthonormalized() * Basis.from_scale(Vector3.ONE * (0.97 + 0.06 * float(members[n][2]))), seat.origin))
			batch.set_instance_custom_data(n, Color(float(members[n][1]), float(members[n][2]), 0, 0))
		var people := MultiMeshInstance3D.new()
		people.name = "Fans_" + key.replace("/", "_")
		people.multimesh = batch
		people.material_override = per_person[id]
		people.layers = 2
		people.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(people)
	return materials


## Everything at floor level round the ring: crowd barrier, the commentary table and the
## three judges' tables, the entrance tunnel with its carpet, and ring steps.
## Returns the seats of the people who work there.
static func _ringside(parent: Node3D, floor_y: float, first_tier: float) -> Array[Transform3D]:
	var staff: Array[Transform3D] = []
	var font := load("res://assets/fonts/barlow-condensed-latin-800-italic.woff2") as Font
	var black := _mat(Color("#0b0b0d"), 0.6)
	var gold := _mat(Color("#b08a3c"), 0.35, 0.8)
	# Crowd barrier round the clear floor, open at the aisle.
	var board := 3
	for side in 4:
		var turn := float(side) * PI * 0.5
		var out := Vector3(sin(turn), 0, cos(turn))
		var along := Vector3(cos(turn), 0, -sin(turn))
		var pieces: Array = [[0.0, FLOOR_CLEAR * 2.0]]
		if side == 2:
			var part := FLOOR_CLEAR - 2.3
			pieces = [[-(2.3 + part * 0.5), part], [2.3 + part * 0.5, part]]
		for piece: Array in pieces:
			var wall := _box(parent, Vector3(float(piece[1]), 1.0, 0.12), out * FLOOR_CLEAR + along * float(piece[0]) + Vector3(0, floor_y + 0.5, 0), black)
			wall.rotation = Vector3(0, turn, 0)
			var rail := _box(parent, Vector3(float(piece[1]), 0.05, 0.16), out * FLOOR_CLEAR + along * float(piece[0]) + Vector3(0, floor_y + 1.02, 0), gold)
			rail.rotation = Vector3(0, turn, 0)
			# Sponsor boards along the inside of the barrier, facing the ring and the cameras.
			var count := int(float(piece[1]) / 3.0)
			for n in count:
				var shift := float(piece[0]) + (float(n) - float(count - 1) * 0.5) * (float(piece[1]) / float(count))
				_board(parent, str(SPONSORS[board % SPONSORS.size()]), out * (FLOOR_CLEAR - 0.075) + along * shift + Vector3(0, floor_y + 0.5, 0), 0.9, -out, false)
				board += 1

	# Tables: commentary on the +X side (three seats), judges on the other three sides.
	var tables: Array = [[Vector3(5.5, 0, 0.3), 3.4, 3]]      # the judges sit in the front row; their tables are gone
	var screen := StandardMaterial3D.new()
	screen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	screen.albedo_color = Color(0.35, 0.5, 0.75)
	for table: Array in tables:
		var at: Vector3 = table[0]
		var width := float(table[1])
		var toward := Vector3(-signf(at.x), 0, 0) if absf(at.x) > absf(at.z) else Vector3(0, 0, -signf(at.z))
		var turn := atan2(toward.x, toward.z)
		var side_step := Vector3(toward.z, 0, -toward.x)
		if true:
			var top := _box(parent, Vector3(width, 0.06, 0.8), at + Vector3(0, floor_y + 0.76, 0), _mat(Color("#15161a"), 0.4))
			top.rotation = Vector3(0, turn, 0)
		var front := _box(parent, Vector3(width, 0.74, 0.05), at + toward * 0.38 + Vector3(0, floor_y + 0.37, 0), black)
		front.rotation = Vector3(0, turn, 0)
		if width <= 2.0 or _board(parent, "boxing_den_board", at + toward * 0.41 + Vector3(0, floor_y + 0.37, 0), 0.7, toward, false) == null:
			var sign_text := _text(parent, "BOXING DEN" if width > 2.0 else "JUDGE", font, 0.3 if width > 2.0 else 0.2, Color("#d9b45a"))
			sign_text.position = at + toward * 0.41 + Vector3(0, floor_y + 0.4, 0)
			sign_text.rotation = Vector3(0, turn, 0)
		for seat in int(table[2]):
			var shift := (float(seat) - float(int(table[2]) - 1) * 0.5) * 1.05
			staff.append(Transform3D(Basis(Vector3.UP, turn), at - toward * 0.72 + side_step * shift + Vector3(0, floor_y, 0)))
			_prop(parent, "chair", at - toward * 0.78 + side_step * shift + Vector3(0, floor_y, 0), 0.86, toward)
			if width > 2.0:
				_prop(parent, "mic", at + side_step * (shift + 0.3) - toward * 0.1 + Vector3(0, floor_y + 0.78, 0), 0.3, -toward)
				var monitor := _box(parent, Vector3(0.42, 0.26, 0.03), at + side_step * shift + toward * 0.15 + Vector3(0, floor_y + 0.95, 0), screen)
				monitor.rotation = Vector3(0, turn, 0)

	# Entrance: a tunnel in the far stand, a carpet down the aisle, steps up to the apron.
	var mouth := -(first_tier - 0.5)
	_box(parent, Vector3(4.4, 3.3, 8.0), Vector3(0, floor_y + 1.65, mouth - 4.0), _mat(Color("#050506"), 0.9))
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color(0.0, 0.0, 0.0)
	_box(parent, Vector3(3.2, 2.7, 0.05), Vector3(0, floor_y + 1.35, mouth + 0.03), dark)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(0.2, 0.14, 0.06)       # a dull edge light, not a beacon behind the ring
	_box(parent, Vector3(0.05, 2.8, 0.06), Vector3(-1.63, floor_y + 1.4, mouth + 0.06), glow)
	_box(parent, Vector3(0.05, 2.8, 0.06), Vector3(1.63, floor_y + 1.4, mouth + 0.06), glow)
	_box(parent, Vector3(3.3, 0.05, 0.06), Vector3(0, floor_y + 2.8, mouth + 0.06), glow)
	var arch := _text(parent, "BOXING DEN", font, 0.3, Color("#5a4420"))
	arch.shaded = false
	arch.position = Vector3(0, floor_y + 3.05, mouth + 0.07)
	_box(parent, Vector3(2.6, 0.02, absf(mouth) - 3.7), Vector3(0, floor_y + 0.01, (mouth - 3.7) * 0.5), _mat(Color("#4a0c10"), 0.95))
	for step in 3:
		_box(parent, Vector3(1.3, 0.3, 0.34), Vector3(0, floor_y + 0.15 + 0.3 * float(step), -4.75 + 0.34 * float(step)), black)
	# Working light over the floor round the ring, so the tables and officials can be seen.
	for spot: Vector3 in [Vector3(6.0, 3.2, 0), Vector3(-6.0, 3.2, 0), Vector3(0, 3.2, 6.0), Vector3(0, 3.2, -6.0)]:
		var lamp := OmniLight3D.new()
		lamp.position = spot
		lamp.omni_range = 7.0
		lamp.light_energy = 1.1
		lamp.light_color = Color(1.0, 0.94, 0.86)
		lamp.shadow_enabled = false
		parent.add_child(lamp)
	var walk_light := SpotLight3D.new()
	walk_light.position = Vector3(0, 6.5, -6.0)
	parent.add_child(walk_light)
	walk_light.look_at(Vector3(0, floor_y, -9.5))
	walk_light.spot_range = 20.0
	walk_light.spot_angle = 26.0
	walk_light.light_energy = 3.0
	walk_light.light_color = Color(1.0, 0.93, 0.8)
	return staff


## A corner stool, returned so the fight scene can show or hide it.
static func stool(parent: Node3D, at: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = at
	parent.add_child(root)
	var seat := MeshInstance3D.new()
	var seat_mesh := CylinderMesh.new()
	seat_mesh.top_radius = 0.17
	seat_mesh.bottom_radius = 0.17
	seat_mesh.height = 0.05
	seat.mesh = seat_mesh
	seat.material_override = _mat(Color("#15110f"), 0.5)
	seat.position = Vector3(0, 0.4, 0)
	root.add_child(seat)
	var leg := MeshInstance3D.new()
	var leg_mesh := CylinderMesh.new()
	leg_mesh.top_radius = 0.025
	leg_mesh.bottom_radius = 0.12
	leg_mesh.height = 0.38
	leg.mesh = leg_mesh
	leg.material_override = _mat(Color("#b9bcc2"), 0.3, 0.9)
	leg.position = Vector3(0, 0.19, 0)
	root.add_child(leg)
	return root


static func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node


static func _mat(color: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m
