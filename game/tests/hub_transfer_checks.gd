extends "res://tests/hub_dock_checks.gd"

## The main scene's base with one or two whole pilots in its lobby, each with a save and a
## terminal of their own, for the tests of the transfer terminal (#3337). A base script,
## so each of them keeps under the 300-line limit.

const Poses := preload("res://tests/test_coop_lobby_poses.gd")
const MATE_PATH: String = "user://t3337_mate_%d.json"

## The other pilots, in the order they came in.
var _others: Array[CoopBasePilot] = []


func _open(preset: int, open_now: bool = true) -> String:
	_others.clear()
	return super._open(preset, open_now)


func _done(problem: String) -> String:
	for i: int in _others.size():
		_others[i].stop()
		DirAccess.remove_absolute(MATE_PATH % i)
	return super._done(problem)


## Hosts, and lets `mates` more pilots in, who come to the scene's base; "" once the host
## may deal with each. Each has 20 of two components and 6 miners of two kinds.
func _meet(mates: int) -> String:
	_hub.coop.press(CoopStationRows.HOST)
	for i: int in mates:
		_others.append(_pilot(i))
		_others[i].hub.coop.press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, _hub.coop.lobby_host.port])
		if not _until(func() -> bool: return _others[i].hub.coop.screen() == CoopStationRows.LOBBY):
			return "pilot %d never came in" % (i + 2)
		_stand(i, 1)
	var there: bool = _until(func() -> bool: return _hub.transfer.others().size() == mates \
		and _hub.transfer.others().all(func(player: CoopLobbyPlayer) -> bool: return _hub.transfer.may_deal(player)))
	_run(40)  # Asked for a list sooner, the host says BUSY.
	return "" if there else "not everybody came to the base"


func _pilot(i: int) -> CoopBasePilot:
	var profile: Profile = Profile.new()
	profile.lasting_number = 500 + i
	profile.story_seed = 40 + i
	profile.bank({"scrap_alloy": 20, "core_glass": 20})
	for miner: int in 6:
		profile.crew.append({Profile.CREW_ID: "crew-%d" % (miner + 1),
			Profile.CREW_ROLE: "surveyor" if miner % 2 == 0 else "reactor_hand", Profile.CREW_RANK: miner % 2 * 2 + 1})
	ProfileStore.new(MATE_PATH % i).save(profile)
	return CoopBasePilot.new(3337 + i, [], ProfileStore.new(MATE_PATH % i))


## Pilot `i` of the others stands in the base of player `base`.
func _stand(i: int, base: int) -> void:
	Poses._stand(_others[i].hub.coop.lobby, base, 0.1)


func _step() -> void:
	for pilot: CoopBasePilot in _others:
		pilot.step()
	super._step()


func _run(frames: int) -> void:
	for frame: int in frames:
		_step()
		OS.delay_usec(300)


func _terminal(i: int) -> HubTransfer:
	return _others[i].hub.transfer


func _words(key: String, values: Dictionary = {}) -> String:
	return _hub.transfer.words.say(key, values)


func _use() -> String:
	var used: bool = AcceptanceBaseWalk.choose_station(_main, _hub, HubTransfer.STATION)
	_run(10)
	return "" if used else "the terminal was not taken into use"


## Presses the row of each of `actions` with the stick and A, as the pilot does; what is
## wrong, or "".
func _tell(actions: Array[String]) -> String:
	for action: String in actions:
		if not AcceptanceBaseWalk.press_in_station(_main, _hub, {"action": HubText.ACTION_OUTSIDE,
				"station": HubTransfer.STATION, "do": action}):
			return "no row does \"%s\": %s" % [action, _hub.text.lines()]
	_run(10)
	return ""


## Waits until both sides read the same list.
func _settled(i: int) -> bool:
	return _until(func() -> bool:
		var mine: CoopLobbyDeal = _hub.transfer.list()
		var theirs: CoopLobbyDeal = _terminal(i).list()
		return mine != null and theirs != null and mine.own.same_as(theirs.others) and theirs.own.same_as(mine.others))


## The words on the station's screen, its rows and its picture.
func _shown() -> Array[String]:
	var out: Array[String] = _hub.stations.screen(HubTransfer.STATION).texts()
	var view: HubBoardView = _view()
	if view != null and view.visible:
		for id: String in view.items:
			out.append_array(view.item_texts(id))
	return out


func _view() -> HubBoardView:
	return _hub.stations.board_view(HubTransfer.STATION)


## Waits until the screen shows all of `wanted`; what it shows instead, or "".
func _reads(wanted: Array[String]) -> String:
	var all: bool = _until(func() -> bool:
		var shown: String = "\n".join(_shown())
		return wanted.all(func(words: String) -> bool: return shown.contains(words)))
	return "" if all else "the screen reads %s, not %s" % [_shown(), wanted]
