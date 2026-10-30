extends SceneTree
## The real quit button must stop the process before the watchdog does.

const Launch := preload("res://ui/story/launch.gd")


func _initialize() -> void:
	create_timer(3.0, true, false, true).timeout.connect(func() -> void: quit(3))
	run.call_deferred()


func run() -> void:
	var launch := Launch.new()
	root.add_child(launch)
	launch.show_title()
	if OS.get_cmdline_user_args().has("--from-pause"):
		launch.start_mission()
		launch.show_pause()
	for button in launch.page.buttons:
		if button.get_meta("choice") == "quit":
			button.pressed.emit()
			return
	printerr("FAIL: quit button missing")
	quit(1)
