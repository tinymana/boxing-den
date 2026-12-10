extends SceneTree
## Command-line test runner. Exit code 0 = all passed.
##
##   godot --headless --import        (once, so class names resolve)
##   godot --headless -s tests/run_tests.gd

func _init() -> void:
	var tests := SimTests.new()
	quit(0 if tests.run() else 1)
