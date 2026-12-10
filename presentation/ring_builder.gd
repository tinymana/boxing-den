class_name RingBuilder
extends RefCounted
## Builds the PLACEHOLDER ring and arena from primitive shapes: canvas, apron,
## posts, ropes, corner pads, stools, arena lights and a dark house with
## out-of-focus lights. To be replaced by Blender assets.

const PLATFORM_HEIGHT := 0.0   # the canvas sits at y = 0 so sim metres map 1:1


static func build(parent: Node3D, ring_half: float, low_fx: bool = false) -> Dictionary:
	var half := ring_half + 0.45            # canvas edge (ropes sit at ring_half + 0.15)
	var rope_at := ring_half + 0.15
	var info := {"rope_at": rope_at, "corners": []}

	# Canvas and apron.
	var canvas := _box(parent, Vector3(half * 2.0, 0.12, half * 2.0), Vector3(0, -0.06, 0), _mat(Color("#a9a497"), 0.9))
	canvas.name = "Canvas"
	_box(parent, Vector3(half * 2.0 + 0.04, 1.0, half * 2.0 + 0.04), Vector3(0, -0.62, 0), _mat(Color("#0b0b0c"), 0.6))
	# Centre logo ring on the canvas (flat disc).
	var disc := MeshInstance3D.new()
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = 1.25
	disc_mesh.bottom_radius = 1.25
	disc_mesh.height = 0.004
	disc_mesh.radial_segments = 64
	disc.mesh = disc_mesh
	disc.material_override = _mat(Color("#6e1414"), 0.8)
	disc.position = Vector3(0, 0.003, 0)
	parent.add_child(disc)
	var inner := MeshInstance3D.new()
	var inner_mesh := CylinderMesh.new()
	inner_mesh.top_radius = 1.12
	inner_mesh.bottom_radius = 1.12
	inner_mesh.height = 0.004
	inner_mesh.radial_segments = 64
	inner.mesh = inner_mesh
	inner.material_override = _mat(Color("#a9a497"), 0.9)
	inner.position = Vector3(0, 0.005, 0)
	parent.add_child(inner)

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

	# Arena floor and house.
	_box(parent, Vector3(60, 0.1, 60), Vector3(0, -1.17, 0), _mat(Color("#060606"), 0.9))
	var lights_root := Node3D.new()
	lights_root.name = "HouseLights"
	parent.add_child(lights_root)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.86, 0.6)
	var orb := SphereMesh.new()
	orb.radius = 0.16
	orb.height = 0.32
	orb.radial_segments = 8
	orb.rings = 4
	for n in 90:
		var angle := rng.randf() * TAU
		var radius := rng.randf_range(16.0, 26.0)
		var light := MeshInstance3D.new()
		light.mesh = orb
		light.material_override = glow
		light.position = Vector3(cos(angle) * radius, rng.randf_range(3.0, 12.0), sin(angle) * radius)
		light.scale = Vector3.ONE * rng.randf_range(0.6, 1.8)
		lights_root.add_child(light)

	# Lighting rig: four warm spots over the ring, a cool rim, and a dim fill.
	var spot_positions := [Vector3(-3.2, 7.5, -3.2), Vector3(3.2, 7.5, -3.2), Vector3(3.2, 7.5, 3.2), Vector3(-3.2, 7.5, 3.2)]
	for pos: Vector3 in spot_positions:
		var spot := SpotLight3D.new()
		spot.position = pos
		spot.light_color = Color(1.0, 0.93, 0.82)
		spot.light_energy = 4.5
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
	env.background_color = Color("#020202")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#3a332c")
	env.ambient_light_energy = 0.4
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
