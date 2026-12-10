extends Control
## Developer report: runs the simulation tests and a batch of fights, shows the
## result on screen and writes it to res://test_output/report.txt.
## Run this scene from the editor (open tests/dev_report.tscn, press F6).

const OUT_DIR := "res://test_output"
const BATCH_FIGHTS := 200

var _label: RichTextLabel


func _ready() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color.BLACK
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	_label = RichTextLabel.new()
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_label.offset_left = 40.0
	_label.offset_top = 30.0
	_label.offset_right = -40.0
	_label.offset_bottom = -30.0
	_label.add_theme_font_size_override("normal_font_size", 22)
	_label.scroll_following = true
	add_child(_label)
	_label.text = "Running simulation tests and %d fights. This takes a minute or two..." % BATCH_FIGHTS
	await get_tree().process_frame
	await get_tree().process_frame

	var started := Time.get_ticks_msec()
	var tests := SimTests.new()
	var ok := tests.run()
	var report := "\n".join(tests.lines)
	_label.text = report + "\n\nRunning %d fights..." % BATCH_FIGHTS
	await get_tree().process_frame
	await get_tree().process_frame

	report += "\n\n" + BatchReport.run(BATCH_FIGHTS, 1, 3, "vale", "brask")
	report += "\n\nGodot %s, total %.1f s\n%s" % [
		Engine.get_version_info()["string"],
		float(Time.get_ticks_msec() - started) / 1000.0,
		"ALL TESTS PASSED" if ok else "TESTS FAILED",
	]
	_label.text = report
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var file := FileAccess.open(OUT_DIR + "/report.txt", FileAccess.WRITE)
	if file != null:
		file.store_string(report + "\n")
		file.close()
