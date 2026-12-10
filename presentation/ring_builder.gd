class_name RingBuilder
extends RefCounted
## Builds the PLACEHOLDER ring and arena from primitive shapes: canvas, apron,
## posts, ropes, corner pads, stools, a lighting truss, raked stands with a
## crowd of simple figures under a red wash, and an LED ribbon round the house.
## To be replaced by Blender assets.

const PLATFORM_HEIGHT := 0.0   # the canvas sits at y = 0 so sim metres map 1:1
const CROWD_SHADER := """
shader_type spatial;
// One spectator. UV.x marks the part (clothes, trousers, skin, hair); the batch gives each
// person a clothes colour (COLOR) and a skin tone plus a sway phase (INSTANCE_CUSTOM).
varying vec3 tone;
varying float phase;
void vertex() {
	tone = INSTANCE_CUSTOM.rgb;
	phase = INSTANCE_CUSTOM.a;
	float up = smoothstep(0.4, 1.3, VERTEX.y);
	VERTEX.x += sin(TIME * (1.1 + phase) + phase * 40.0) * 0.02 * up;
	VERTEX.y += max(0.0, sin(TIME * (2.0 + phase * 2.0) + phase * 17.0) - 0.6) * 0.06 * up;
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
	_house(parent, low_fx)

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
	for side in 4:
		var skirt := _text(parent, "BOXING DEN", font, 0.75, Color("#d9b45a"))
		var turn := float(side) * PI * 0.5
		skirt.position = Vector3(sin(turn), 0, cos(turn)) * (half + 0.03) + Vector3(0, -0.5, 0)
		skirt.rotation = Vector3(0, turn, 0)
		var small := _text(parent, "TINY MANA STUDIOS", font, 0.22, Color("#e8e2d0"))
		small.position = Vector3(sin(turn), 0, cos(turn)) * (half + 0.03) + Vector3(0, -0.93, 0)
		small.rotation = Vector3(0, turn, 0)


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
static func _house(parent: Node3D, low_fx: bool) -> void:
	var floor_y := -1.17
	_box(parent, Vector3(70, 0.1, 70), Vector3(0, floor_y - 0.05, 0), _mat(Color("#070506"), 0.9))
	var first_tier := 10.5
	var last_row := 27.0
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
	var radius := 5.4
	while radius <= last_row:
		var seat_y := floor_y + maxf(0.0, (radius - first_tier) / row_step + 1.0) * rise
		var count := int(TAU * radius / (0.62 if not low_fx else 0.75))
		var offset := rng.randf() * TAU
		for n in count:
			if rng.randf() < 0.06:
				continue       # empty seat
			var angle := offset + TAU * float(n) / float(count)
			var at := Vector3(cos(angle) * radius, seat_y, sin(angle) * radius)
			var clear := true
			for platform in BroadcastCamera.PLATFORMS:
				if Vector2(at.x - platform.x, at.z - platform.z).length() < 1.6:
					clear = false
			if not clear:
				continue
			var facing := Basis(Vector3.UP, -angle - PI * 0.5 + rng.randf_range(-0.25, 0.25))
			seats.append(Transform3D(facing.scaled(Vector3(1, rng.randf_range(0.9, 1.12), 1)), at))
		radius += row_step
	# Blender-built spectators (blender/build_crowd.py): four seated poses, drawn in batches.
	# Per person: clothes colour (instance colour), skin tone and a sway phase (custom data).
	var crowd_scene := (load("res://assets/models/crowd.glb") as PackedScene).instantiate()
	var poses: Array[Mesh] = []
	for node in crowd_scene.find_children("*", "MeshInstance3D", true, false):
		poses.append((node as MeshInstance3D).mesh)
	crowd_scene.free()
	var crowd_shader := Shader.new()
	crowd_shader.code = CROWD_SHADER
	var crowd_mat := ShaderMaterial.new()
	crowd_mat.shader = crowd_shader
	var shirts := [Color("#1d1d22"), Color("#2a2326"), Color("#3a1a1c"), Color("#22262e"), Color("#4a4640"), Color("#77726b"), Color("#5a1f22"), Color("#15161a"), Color("#9a958f"), Color("#27303f"), Color("#b9b2a6")]
	var skins := [Color("#d2a37f"), Color("#b98562"), Color("#8a5c40"), Color("#5c3b28"), Color("#e0b999")]
	var weights := [0.5, 0.2, 0.18, 0.12]     # mostly watching; some lean in, some are up
	var groups: Array = [[], [], [], []]
	for seat in seats:
		var roll := rng.randf()
		var pick := 0
		while pick < 3 and roll > float(weights[pick]):
			roll -= float(weights[pick])
			pick += 1
		(groups[pick] as Array).append(seat)
	for pose in mini(poses.size(), 4):
		var members: Array = groups[pose]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.use_custom_data = true
		batch.mesh = poses[pose]
		batch.instance_count = members.size()
		for n in members.size():
			batch.set_instance_transform(n, members[n])
			batch.set_instance_color(n, shirts[rng.randi() % shirts.size()])
			var tone: Color = skins[rng.randi() % skins.size()]
			batch.set_instance_custom_data(n, Color(tone.r, tone.g, tone.b, rng.randf()))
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
		var sign_text := _text(parent, "BOXING DEN" if n % 2 == 0 else "CHAMPIONS ARE BUILT", font, 1.1, Color("#ffcf6a"))
		sign_text.shaded = false
		sign_text.position = Vector3(sin(angle), 0, cos(angle)) * (last_row + 1.1) + Vector3(0, ribbon_y, 0)
		sign_text.rotation = Vector3(0, angle + PI, 0)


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
