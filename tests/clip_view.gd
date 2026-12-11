extends Node3D
## Developer view: one boxer playing one clip, seen from the front and the side.
## --clip=<name>  --body=<white|black|asian|latino>
func _ready() -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, 25, 0)
	add_child(light)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.22, 0.24, 0.27)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.6
	add_child(env)
	for n in 2:
		var data := FighterGenerator.make(7)
		data["appearance"]["model"] = Game.arg("body", "white")
		var rig := FighterRig.new()
		add_child(rig)
		rig.setup(FighterProfile.from_dict(data))
		rig.ring_limit = 50.0
		rig.perform(Game.arg("clip", "clinch"))
		var at := Vector3(-1.2 + 2.4 * float(n), 0, 0)
		rig.snap_to(at, at + (Vector3(0, 0, 1) if n == 0 else Vector3(1, 0, 0)))
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.6
	add_child(cam)
	cam.position = Vector3(0, 1.0, 6)
	cam.current = true
