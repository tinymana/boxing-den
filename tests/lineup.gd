extends Node3D
## Developer view: every model in assets/models/ringside stood in a row, named.
func _ready() -> void:
	var names: Array[String] = []
	for file in DirAccess.get_files_at("res://assets/models/ringside"):
		if file.ends_with(".glb"):
			names.append(file.get_basename())
	names.sort()
	var only := Game.arg("only", "")
	if only != "":
		names.assign(only.split(","))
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
	var per_row := int(Game.arg("row", "7"))
	if Game.has_arg("file"):
		# --file=<glb>: every mesh inside one file, side by side (static crowd poses).
		names.clear()
		var scene := (load(Game.arg("file")) as PackedScene).instantiate()
		var meshes := scene.find_children("*", "MeshInstance3D", true, false)
		for n in meshes.size():
			var copy := MeshInstance3D.new()
			copy.mesh = (meshes[n] as MeshInstance3D).mesh
			copy.position = Vector3((n % per_row) * 1.9, -(n / per_row) * 2.6, 0)
			copy.rotation.y = float(Game.arg("turn", "0.5"))
			add_child(copy)
			names.append(str(meshes[n].name))
		scene.free()
	for n in names.size():
		var node := RingBuilder._prop(self, names[n], Vector3((n % per_row) * 1.9, -(n / per_row) * 2.6, 0), 1.8, Vector3(0, 0, 1))
		var tag := Label3D.new()
		tag.text = names[n]
		tag.pixel_size = 0.004
		tag.position = Vector3((n % per_row) * 1.9, -(n / per_row) * 2.6 - 0.15, 0.3)
		add_child(tag)
	var rows := (names.size() + per_row - 1) / per_row
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(rows * 2.6 + 0.2, per_row * 1.9 * 9.0 / 16.0)
	cam.position = Vector3((per_row - 1) * 0.95, -(rows - 1) * 1.3 + 0.85, 10)
	add_child(cam)
	cam.current = true
