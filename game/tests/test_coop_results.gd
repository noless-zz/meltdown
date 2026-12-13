extends RefCounted

## Co-op results banked into every player's own profile (#2302): the host
## sends what the run banks, each client saves it to its own profile, all gain
## the same crew, and a player who left gains nothing from after they left.

const RUN_SEED: int = 31337
const HOST: int = 1
const STAYS: int = 2
const LEAVES: int = 3


func test_every_client_saves_the_results_to_its_own_profile() -> String:
	var received: CoopResults = _received()
	if received == null:
		return "the results message did not decode"
	var paths: Array[String] = ["user://test_coop_results_a.json", "user://test_coop_results_b.json"]
	var starts: Array[Dictionary] = [{"scrap_plate": 5}, {}]
	for index: int in paths.size():
		var profile: Profile = Profile.new()
		profile.bank(starts[index])
		var problem: String = CoopBanking.bank(profile, _roles(), received.run_seed, received.for_player(STAYS))
		if problem != "":
			return problem
		var store: ProfileStore = ProfileStore.new(paths[index])
		if not store.save(profile):
			return store.message
		var saved: Profile = store.load_profile()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(paths[index]))
		var expected: int = int(starts[index].get("scrap_plate", 0)) + 3 + 4
		if saved.count_of("scrap_plate") != expected or saved.count_of("coil") != 1:
			return "client %d saved %s, not %d scrap plates and a coil" % [index, saved.banked, expected]
		if saved.crew.size() != 3:
			return "client %d saved %d crew, not 3" % [index, saved.crew.size()]
	return ""


func test_two_different_profiles_gain_the_same_crew() -> String:
	var received: CoopResults = _received()
	var veteran: Profile = Profile.new()
	CrewRoster.add_rescued(veteran, _roles(), 5, 0, 2)  # Already has two crew of their own.
	var fresh: Profile = Profile.new()
	for profile: Profile in [veteran, fresh]:
		var problem: String = CoopBanking.bank(profile, _roles(), received.run_seed, received.for_player(STAYS))
		if problem != "":
			return problem
	var earned_by_veteran: Array[String] = CrewRoster.roles_of(veteran).slice(2)
	var earned_by_fresh: Array[String] = CrewRoster.roles_of(fresh)
	if earned_by_fresh.size() != 3:
		return "a fresh profile gained %d crew, not 3" % earned_by_fresh.size()
	return "" if earned_by_veteran == earned_by_fresh else "the two profiles gained %s and %s" % [
		earned_by_veteran, earned_by_fresh]


func test_a_player_who_left_gets_nothing_from_after() -> String:
	var received: CoopResults = _received()
	var left: Profile = Profile.new()
	var problem: String = CoopBanking.bank(left, _roles(), received.run_seed, received.for_player(LEAVES))
	if problem != "":
		return problem
	if left.count_of("scrap_plate") != 3 or left.count_of("coil") != 0 or left.crew.size() != 1:
		return "the player who left after level 1 banked %s and %d crew" % [left.banked, left.crew.size()]
	return "" if received.for_player(9).is_empty() else "a player never in the run got results"


func test_results_round_trip_and_reject_bad_input() -> String:
	var results: CoopResults = _results()
	if results.record_escape(2, {"x": -1}, 0, [HOST]) == "" or results.record_escape(2, {7: 1}, 0, [HOST]) == "":
		return "a bad count was recorded"
	if results.record_escape(300, {}, 0, [HOST]) == "":
		return "a level past 255 was recorded"
	var received: CoopResults = _received()
	if received.run_seed != RUN_SEED or received.escapes.size() != 2:
		return "the results came back as seed %d with %d escapes" % [received.run_seed, received.escapes.size()]
	if CoopLobbyMessages.encode_results(received) != results.message():
		return "the results did not round trip"
	var bytes: PackedByteArray = results.message()
	if not CoopLobbyMessages.decode(bytes.slice(0, bytes.size() - 2)).has("error"):
		return "a cut results message decoded"
	return ""


## The host's record: level 1 escaped by all three, level 2 after LEAVES left.
func _results() -> CoopResults:
	var results: CoopResults = CoopResults.new(RUN_SEED)
	results.record_escape(0, {"scrap_plate": 3}, 1, [HOST, STAYS, LEAVES])
	results.record_escape(1, {"scrap_plate": 4, "coil": 1}, 2, [HOST, STAYS])
	return results


func _received() -> CoopResults:
	var message: Dictionary = CoopLobbyMessages.decode(_results().message())
	return message.get("results", null)


func _roles() -> CrewRoles:
	return CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))
