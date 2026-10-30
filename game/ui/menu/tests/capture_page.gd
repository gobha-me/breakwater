extends SceneTree
## Captures actual story/menu states with the existing viewport capture autoload.

const Launch := preload("res://ui/story/launch.gd")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	root.size = Vector2i(1280, 720)
	root.get_node("Capture").process_mode = Node.PROCESS_MODE_ALWAYS
	var launch := Launch.new()
	root.add_child(launch)
	for arg in OS.get_cmdline_user_args():
		match arg:
			"--story-screen=pause":
				launch.start_mission()
				launch.show_pause()
			"--story-screen=crew":
				launch.intro_index = 1
				launch.show_intro()
