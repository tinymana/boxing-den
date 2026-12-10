extends Node3D
## Developer view: the auto-rigged people walking, standing, sitting and holding a card.
func _ready() -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, 25, 0)
	add_child(light)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.25, 0.27, 0.3)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.7
	add_child(env)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	floor_mesh.mesh = plane
	add_child(floor_mesh)
	var ids := PersonRig.available()
	ids.sort()
	if Game.arg("only", "") != "":
		ids = Array(Game.arg("only").split(","))
	for n in ids.size():
		for mode in 4:
			var person := PersonRig.new()
			add_child(person)
			if not person.setup(str(ids[n])):
				continue
			var x := float(n) * 1.5
			match mode:
				0: person.stand_at(Vector3(x, 0, 0), Vector3(0, 0, 1))
				1:
					person.stand_at(Vector3(x, 0, -2.5), Vector3(0, 0, 1))
					person.walk_path([Vector3(x, 0, -1.0), Vector3(x, 0, -2.5)] as Array[Vector3], true)
				2: person.sit_at(Vector3(x, 0, -5.0), Vector3(0.6, 0, 1))
				3:
					person.stand_at(Vector3(x, 0, -7.5), Vector3(0, 0, 1))
					person.show_card(1 + n % 12)
	var cam := Camera3D.new()
	cam.position = Vector3(float(ids.size() - 1) * 0.75, 2.4, -3.2)
	add_child(cam)
	cam.look_at(Vector3(float(ids.size() - 1) * 0.75, 1.5, -7.5))
	cam.fov = 62.0
	cam.current = true
