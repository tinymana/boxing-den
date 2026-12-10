extends Node3D
## Developer view: the injury system on every body, one severity per column.
## --bodies=asian,black  --levels=0,1,2,3  --dry (bleeding stopped)  --scars  --zoom=<metres>
func _ready() -> void:
	var bodies := Game.arg("bodies", "asian,black,latino,white").split(",")
	var levels := Game.arg("levels", "0,1,2,3").split(",")
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, 20, 0)
	add_child(light)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.2, 0.22, 0.25)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.6
	add_child(env)
	var zoom := float(Game.arg("zoom", "0.34"))
	var body_shot := Game.has_arg("torso")
	for row in bodies.size():
		for column in levels.size():
			var data := FighterGenerator.make(100 + row)
			data["appearance"]["model"] = bodies[row]
			data["appearance"].erase("skin")
			if Game.has_arg("skin"):
				data["appearance"]["skin"] = "#" + Game.arg("skin")
			var rig := FighterRig.new()
			add_child(rig)
			rig.setup(FighterProfile.from_dict(data))
			var spot := Vector3(column * zoom * 1.05, -row * zoom * 1.05, -row * 3.0)
			rig.snap_to(spot, spot + Vector3(0, 0, 5))
			var level := float(levels[column])
			var all := {"bruise": {}, "wound": {}, "blood": {}, "swell": {}}
			for place: String in InjuryRecord.BRUISE_PLACES:
				all["bruise"][place] = level
				all["swell"][place] = level / 3.0
			for place: String in InjuryRecord.WOUND_PLACES:
				all["wound"][place] = level
				all["blood"][place] = 0.0 if Game.has_arg("dry") else 1.0
			rig.set_condition([0.0, 0.0], [0.0, 0.0], [0.0, 0.0], 0.2)
			rig.set_injuries(all, {"brow_L": 3, "cheek_R": 3, "nose": 2, "lip": 2} if Game.has_arg("scars") else {})
			rig.set_injury_look(column if Game.has_arg("vary") else 0, 5)
			rig.set_meta("spot", spot)
			if Game.has_arg("shape"):
				for index in rig._mesh.get_blend_shape_count():
					rig._mesh.set_blend_shape_value(index, 1.0 if Game.arg("shape").split(",")[column % Game.arg("shape").split(",").size()] == str(rig._mesh.mesh.get_blend_shape_name(index)) else 0.0)
	var _cam := Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = zoom * 1.05 * maxf(bodies.size(), levels.size() * 9.0 / 16.0)
	add_child(_cam)
	_cam.current = true
	_cam.position = Vector3((levels.size() - 1) * zoom * 0.525, -(bodies.size() - 1) * zoom * 0.525, 6)
	await get_tree().process_frame
	await get_tree().process_frame
	# Freeze everyone in the rest pose (arms out), so nothing hides the face, and put
	# each head (or chest) in the middle of its cell.
	for child in get_children():
		if child is FighterRig:
			var rig := child as FighterRig
			rig.set_process(false)
			rig._player.stop()
			rig._skel.reset_bone_poses()
			var spot: Vector3 = rig.get_meta("spot")
			var eye_height := (rig._eyes[0] as Vector3).y * rig._k
			rig._model.global_position = Vector3(spot.x, spot.y - (eye_height * (0.78 if body_shot else 0.985)), spot.z)
			rig._model.global_rotation = Vector3(0, float(Game.arg("turn", "0")), 0)
