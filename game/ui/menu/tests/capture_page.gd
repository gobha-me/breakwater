extends SceneTree
## Captures actual story/menu states with the existing viewport capture autoload.

const Launch := preload("res://ui/story/launch.gd")
const Witness := preload("res://ui/story/tests/witness.gd")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	root.size = Vector2i(1280, 720)
	root.get_node("Capture").process_mode = Node.PROCESS_MODE_ALWAYS
	root.get_node("Capture").set_process(false)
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
			"--story-screen=briefing":
				launch.start_mission()
			"--story-screen=debrief":
				launch.start_mission()
				launch.page.chosen.emit("deploy")
				Engine.time_scale = 100.0
				var error := Witness.apply(launch.stage.mission, Witness.campaign_zero().missions[0].commands)
				if not error.is_empty():
					push_error(error)
					quit(1)
					return
				await launch.stage.play_events()
				await process_frame
				await process_frame
				Engine.time_scale = 1.0
	root.get_node("Capture").set_process(true)
