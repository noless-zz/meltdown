class_name CoopDealBases
extends RefCounted

## Three pilots at their bases, each with a save on disk, in one lobby over 127.0.0.1,
## for the tests that carry out a deal between two of them (#3336, COOP-8).

const Poses := preload("res://tests/test_coop_lobby_poses.gd")
const DIR: String = "user://test_deal_bases"
const NUMBERS: Array[int] = [111, 222, 333]
const TRIES: int = 3000

var pilots: Array[CoopBasePilot] = []
## A room server in this process, for joining by code; null without.
var service: RoomService = null
var _tag: String
var _seconds: float = 0.0


func _init(tag: String, by_code: bool = false) -> void:
	_tag = tag
	DirAccess.make_dir_recursive_absolute(DIR)
	var roles: CrewRoles = CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))
	for i: int in 3:
		var profile: Profile = Profile.new()
		profile.lasting_number = NUMBERS[i]
		profile.story_seed = 11 + i
		CrewRoster.add_rescued(profile, roles, 11 + i, 2, 4)
		# A role that adds to the ship's hold, as the lobby's ship has to say so.
		profile.crew[0][Profile.CREW_ROLE] = "cargo_rigger"
		profile.bank({"scrap_alloy": 10 + i, "cell_salts": 8})
		ProfileStore.new(_path(i)).save(profile)
	if by_code:
		service = RoomService.new(RoomRegistry.new(3336))
		service.start(0, "127.0.0.1")
	start_apps()


func _path(i: int) -> String:
	return "%s/%s_%d.json" % [DIR, _tag, i]


## All three apps started, from what is on disk.
func start_apps() -> void:
	for i: int in 3:
		pilots.append(CoopBasePilot.new(3336 + i, [], ProfileStore.new(_path(i))))
		if service != null:
			pilots[i].hub.coop.server_address = "127.0.0.1"
			pilots[i].hub.coop.server_port = service.port


func stop_apps() -> void:
	for pilot: CoopBasePilot in pilots:
		pilot.stop()
	pilots.clear()


## Pilot 0 hosts and the others join, in order, so the lobby ids are 1, 2 and 3; ""
## once everyone can deal with everyone.
func meet() -> String:
	if station(0).press(CoopStationRows.HOST) != "":
		return "the lobby did not open"
	if service != null and not until(func() -> bool: return station(0).room_code != ""):
		return "no room code"
	for i: int in [1, 2]:
		if not join(i):
			return "pilot %d never got in: %s" % [i, station(i).join_problem]
	return "" if until(all_clear) else "not everyone can deal with everyone"


func join(i: int) -> bool:
	if service != null:
		CoopStationJoin.ask(station(i), station(0).room_code)
	else:
		station(i).press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, station(0).lobby_host.port])
	return until(func() -> bool: return station(i).screen() == CoopStationRows.LOBBY)


func all_clear() -> bool:
	return range(pilots.size()).all(func(i: int) -> bool:
		var lobby: CoopLobby = station(i).lobby
		return lobby != null and lobby.players.size() == pilots.size() and lobby.players.all(func(player: CoopLobbyPlayer) -> bool:
			return player.id == lobby.my_id or station(i).deals.can_deal_with(player.id)))


func station(i: int) -> CoopStation:
	return pilots[i].hub.coop


func desk(i: int) -> CoopLobbyDealDesk:
	return station(i).lobby.deal_desk


func profile_of(i: int) -> Profile:
	return pilots[i].level_start.run.profile


## Pilots `one` and `two` have a list open with goods of both on it and both approve;
## "" with the last approval not sent yet.
func agree(one: int, two: int) -> String:
	for i: int in 3:
		Poses._stand(station(i).lobby, station(one).lobby.my_id, 0.1)
	if not until(func() -> bool: return station(0).lobby.players.all(func(player: CoopLobbyPlayer) -> bool:
			return player.base == station(one).lobby.my_id)):
		return "the team is not in one base"
	run(ceili(CoopLobbyDealTable.ASK_GAP_S / ShipState.TICK_DT) + 1)  # Asked sooner, a pilot is told BUSY.
	if not desk(one).open_with(station(two).lobby.my_id):
		return "no list may be opened"
	if not until(func() -> bool: return desk(one).is_open() and desk(two).is_open()):
		return "no list opened"
	var refused: String = desk(one).offer(CoopLobbyDealSide.of({"scrap_alloy": 4}, [miner(one, 0), miner(one, 2)]))
	refused += desk(two).offer(CoopLobbyDealSide.of({"cell_salts": 2}, [miner(two, 1)]))
	if refused != "":
		return refused
	if not until(func() -> bool: return desk(one).deal.own.same_as(desk(two).deal.others) \
			and desk(two).deal.own.same_as(desk(one).deal.others)):
		return "the two never held one list"
	desk(one).approve()
	if not until(func() -> bool: return desk(two).deal.other_approved):
		return "an approval never came"
	return desk(two).approve()


## Crew member `index` of a pilot, as a list names them.
func miner(i: int, index: int) -> Dictionary:
	return _miners(profile_of(i))[index]


## Everything a save on disk holds, sorted, without what is set aside in it.
func goods(i: int) -> Array[String]:
	return _listed(_saved(i), [])


## The goods of all saves together, what is set aside counted once: as the taker's
## when their save has noted the deal, else as the giver's.
func total() -> Array[String]:
	var all: Array[String] = []
	for i: int in 3:
		var profile: Profile = _saved(i)
		var aside: Array[DealGoods] = []
		for deal: PilotDeal in profile.deals.pending:
			var done: bool = _saved(NUMBERS.find(deal.other)).deals.noted_with(NUMBERS[i]).has(deal.number)
			aside.append(deal.gets if done else deal.gives)
		all.append_array(_listed(profile, aside))
	all.sort()
	return all


## Whether no save holds anything of a deal any more.
func settled() -> bool:
	return range(3).all(func(i: int) -> bool: return _saved(i).deals.is_empty())


## Every end pilot `i` was told and nobody took, in order.
func told(i: int) -> Array[String]:
	var ends: Array[String] = []
	for one: Dictionary in station(i).deals.told:
		ends.append(one["end"])
	return ends


func step(only: int = -1) -> void:
	_seconds += ShipState.TICK_DT
	if service != null:
		service.poll(_seconds)
	for i: int in pilots.size():
		if only < 0 or only == i:
			pilots[i].step()


func until(done: Callable) -> bool:
	for tries: int in TRIES:
		if done.call():
			return true
		step()
		OS.delay_msec(1)
	return false


func run(steps: int) -> void:
	for _step: int in steps:
		step()
		OS.delay_msec(1)


## Ends everything and passes `problem` on.
func done(problem: String) -> String:
	stop_apps()
	if service != null:
		service.stop()
	for i: int in 3:
		DirAccess.remove_absolute(_path(i))
	return problem


func _saved(i: int) -> Profile:
	return Profile.parse_json(FileAccess.get_file_as_string(_path(i)))


static func _miners(profile: Profile) -> Array[Dictionary]:
	var stories: Array[String] = CrewStories.shipped(CrewRoles.parse_json(
		FileAccess.get_file_as_string(CrewRoles.ROLES_FILE))).of_crew(profile)
	var all: Array[Dictionary] = []
	for index: int in profile.crew.size():
		all.append({"role": profile.crew[index]["role"], "rank": Profile.rank_of(profile.crew[index]), "story": stories[index]})
	return all


static func _listed(profile: Profile, aside: Array[DealGoods]) -> Array[String]:
	var found: Array[String] = []
	var parts: Array[DealGoods] = [DealGoods.of(profile.banked, _miners(profile))]
	for part: DealGoods in parts + aside:
		for id: String in part.components:
			for _one: int in part.components[id]:
				found.append(id)
		for one: Dictionary in part.miners:
			found.append(JSON.stringify(one, "", true))
	found.sort()
	return found
