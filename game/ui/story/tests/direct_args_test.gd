extends SceneTree
## Exercise the real command-line router without starting a mission.

const Launch := preload("res://ui/story/launch.gd")


func _initialize() -> void:
	var expected := OS.get_cmdline_user_args().has("--expect-direct=1")
	var actual := Launch.direct_mission_requested()
	if actual != expected:
		printerr("FAIL: direct mission routing, expected ", expected, " got ", actual)
		quit(1)
	else:
		print("direct args: PASS")
		quit(0)
