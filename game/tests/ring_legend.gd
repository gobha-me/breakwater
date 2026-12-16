extends RefCounted
## A real blocked shove injures one ready engineer while spending another.
## The HUD legend must distinguish lost HP from the actor's dim action ring.


static func check(main: Node3D) -> int:
	var failures := 0
	main.restart(1)
	await main.get_tree().process_frame
	main.input.click(main._engineer_tile(1))
	main.input.shove_toward(BreakwaterMission.DIR_EAST)
	while main.playing:
		await main.get_tree().process_frame
	var actor: Dictionary = main.mission.get_units()[1]
	var victim: Dictionary = main.mission.get_units()[2]
	failures += _expect(
		actor["action"] == BreakwaterMission.ACTION_DONE and victim["action"] == BreakwaterMission.ACTION_READY,
		"the real collision spends only the actor's action"
	)
	var actor_ring: HealthRing = main.units._units[1]["ring"]
	var victim_ring: HealthRing = main.units._units[2]["ring"]
	failures += _expect(
		actor_ring._lit.emission_energy_multiplier == 0.0 and victim_ring._lit.emission_energy_multiplier > 0.0,
		"an injured ready engineer keeps its bright ring while the spent engineer dims"
	)
	failures += _expect(
		victim["hp"] == 1 and victim_ring._arcs[1].material_override == victim_ring._spent,
		"a dark missing-HP arc is separate from dim action state"
	)
	var rows: Label = main.hud._engineers
	var legend := rows.get_tooltip(rows.size * 0.5)
	failures += _expect(
		rows.mouse_filter != Control.MOUSE_FILTER_IGNORE and rows.focus_mode == Control.FOCUS_NONE,
		"the ring legend receives hover without stealing keyboard focus"
	)
	failures += _expect(
		"each lit arc is 1 HP" in legend and "a dark arc is lost HP" in legend,
		"the HUD explains lit and missing health arcs"
	)
	failures += _expect(
		"dim engineer ring means done for this turn" in legend and "brightens next turn" in legend,
		"the HUD explains the spent ring and when it resets"
	)
	main.input.end_turn()
	while main.playing:
		await main.get_tree().process_frame
	failures += _expect(
		actor_ring._lit.emission_energy_multiplier > 0.0, "the real next turn restores the actor's bright ring"
	)
	main.restart(20)
	return failures


static func _expect(condition: bool, label: String) -> int:
	print("  %s ring legend: %s" % ["ok  " if condition else "FAIL", label])
	return 0 if condition else 1
