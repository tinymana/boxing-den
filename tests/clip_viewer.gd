extends Node3D
## Developer tool: renders evenly spaced frames of animation clips from the
## boxer model so they can be reviewed as contact sheets.
##   godot res://tests/clip_viewer.tscn -- --clips=jab_cross,idle_1 --frames=8 --out=res://test_output/clips

func _ready() -> void:
	var clips := Game.arg("clips", "").split(",", false)
	var frames := int(Game.arg("frames", "8"))
	var out_dir := Game.arg("out", "res://test_output/clips")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#3a3a3a")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.7
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 150, 0)
	add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(6, 6)
	floor_mesh.mesh = plane
	add_child(floor_mesh)
	var camera := Camera3D.new()
	add_child(camera)
	camera.fov = 35.0
	var side := Game.has_arg("side")
	camera.look_at_from_position(Vector3(3.6, 1.3, 0.3) if side else Vector3(1.9, 1.4, 3.3), Vector3(0, 1.0, 0.2), Vector3.UP)
	var model := (load("res://assets/models/%s.glb" % Game.arg("model", "boxer_a")) as PackedScene).instantiate() as Node3D
	add_child(model)
	var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player == null:
		print("NO AnimationPlayer in model")
		get_tree().quit(1)
		return
	print("CLIPS ", player.get_animation_list())
	if clips.is_empty():
		get_tree().quit()
		return
	for clip in clips:
		if clip == "rest":
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s/rest_00.jpg" % out_dir, 0.8)
			continue
		if not player.has_animation(clip):
			print("missing clip ", clip)
			continue
		var length := player.get_animation(clip).length
		player.play(clip)
		player.pause()
		for n in frames:
			player.seek(length * float(n) / float(maxi(frames - 1, 1)), true)
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			if Game.has_arg("probe"):
				var skel := model.find_child("Skeleton3D", true, false) as Skeleton3D
				var line := "%s f%d" % [clip, n]
				for b: String in ["mixamorig_Hips", "mixamorig_LeftHand", "mixamorig_RightHand", "mixamorig_LeftFoot"]:
					line += "  %s %s" % [b.substr(10), str(skel.get_bone_global_pose(skel.find_bone(b)).origin.snapped(Vector3.ONE * 0.01))]
				print("PROBE ", line)
			var image := get_viewport().get_texture().get_image()
			image.save_jpg("%s/%s_%02d.jpg" % [out_dir, clip, n], 0.8)
	get_tree().quit()
