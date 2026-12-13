class_name CoopBanking
extends RefCounted

## Banks a co-op run's results into one player's own profile (#2302, COOP-5,
## RUN-7). Each escape the player was present for adds its components to the
## profile (`RunBanking`) and its rescued miners to the crew
## (`CrewRoster.add_rescued`), whose roles come from the run seed and the
## level, so every player of the run gains the same crew. Saving stays with the
## caller's `ProfileStore`.
##
## `escapes` are plain dictionaries {"level_index", "components", "rescued"}
## as `CoopResults.for_player` gives them; meta never reads the net layer.


## Banks `escapes` of the run seeded `run_seed` into `profile`. Returns "" or
## the problems, one per line; a refused escape leaves the others banked.
static func bank(profile: Profile, roles: CrewRoles, run_seed: int, escapes: Array[Dictionary]) -> String:
	var problems: PackedStringArray = PackedStringArray()
	for escape: Dictionary in escapes:
		var level_index: int = escape.get("level_index", -1)
		var components: Dictionary = escape.get("components", {})
		if not components.is_empty():
			var problem: String = RunBanking.bank_escape(profile, components)
			if problem != "":
				problems.append("level %d: %s" % [level_index, problem])
		var rescued: int = escape.get("rescued", 0)
		if rescued > 0:
			var crew_problem: String = CrewRoster.add_rescued(profile, roles, run_seed, level_index, rescued)
			if crew_problem != "":
				problems.append("level %d: %d rescued did not join: %s" % [level_index, rescued, crew_problem])
	return "\n".join(problems)
