extends RefCounted
## Exercise refusals and a real edge collision through the input controller.


static func check(main: Node3D) -> int:
	var failures := 0
	main.restart(20)
	await main.get_tree().process_frame
	main.input.click(main._engineer_tile(0))
	var before: int = main.mission.get_state_hash()
	var sounds: int = main.audio.played.size()
	main.input.shove_toward(BreakwaterMission.DIR_NORTH)
	failures += _expect(main.mission.get_state_hash() == before, "an empty shove changes no mission state")
	failures += _expect(not main.playing, "a refused shove does not start event playback")
	failures += _expect(
		main.audio.played.size() == sounds + 1 and main.audio.played[-1] == "hit",
		"an empty shove plays one existing refusal cue"
	)
	var cue: Label3D = main.input.get_node_or_null("RefusedAction")
	failures += _expect(
		cue != null and cue.visible and cue.modulate.a > 0.9, "a refused shove displays a visible cross"
	)
	sounds = main.audio.played.size()
	main.input.pull_toward(BreakwaterMission.DIR_SOUTH)
	failures += _expect(main.mission.get_state_hash() == before, "an empty pull changes no mission state")
	failures += _expect(main.audio.played.size() == sounds + 1, "an empty pull also gives audible feedback")

	main.restart(1)
	await main.get_tree().process_frame
	main.input.click(main._engineer_tile(1))
	var victim: Node3D = main.units.root_of(2)
	var home := victim.position
	failures += _expect(
		main._engineer_tile(1) == Vector2i(6, 4) and main._engineer_tile(2) == Vector2i(7, 4),
		"seed 1 supplies a real east-edge collision"
	)
	var speed := Engine.time_scale
	Engine.time_scale = 1.0
	sounds = main.audio.played.size()
	main.input.shove_toward(BreakwaterMission.DIR_EAST)
	# Advance real playback deterministically; slow CI frames must not skip
	# over the short outward leg before the assertion can observe it.
	var tweens: Array = main.get_tree().get_processed_tweens()
	for tween in tweens:
		tween.pause()
		tween.custom_step(0.06)
	failures += _expect(victim.position.x > home.x + 0.08, "a blocked shove visibly lurches toward the east edge")
	for tween in tweens:
		if tween.is_valid():
			tween.play()
	while main.playing:
		await main.get_tree().process_frame
	failures += _expect(victim.position.is_equal_approx(home), "the collision animation returns to its legal position")
	failures += _expect(main.mission.get_units()[2]["hp"] == 1, "the blocked shove retains its one-point bump damage")
	var played: PackedStringArray = main.audio.played.slice(sounds)
	failures += _expect(
		"shove" in played and "hit" in played, "the collision plays its existing shove and impact assets"
	)
	Engine.time_scale = speed
	main.restart(20)
	return failures


static func _expect(condition: bool, label: String) -> int:
	print("  %s blocked feedback: %s" % ["ok  " if condition else "FAIL", label])
	return 0 if condition else 1
