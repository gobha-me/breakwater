extends RefCounted
## Test/capture fixture driver; every command still executes in the real extension.


static func campaign_zero() -> Dictionary:
	var path := (
		ProjectSettings.globalize_path("res://").path_join("../tests/logs/campaigns/campaign-0.log").simplify_path()
	)
	return BreakwaterMission.parse_campaign_log(FileAccess.get_file_as_string(path))


static func apply(mission: BreakwaterMission, commands: Array) -> String:
	for command in commands:
		var error: String
		match command.verb:
			"move":
				error = mission.move(command.engineer, command.x, command.y)
			"shove":
				error = mission.shove(command.engineer, command.dir)
			"pull":
				error = mission.pull(command.engineer, command.dir)
			_:
				error = mission.end_turn()
		if not error.is_empty():
			return error
	return ""
