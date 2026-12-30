extends RefCounted

## The main scene with its home base open on a run kept in scratch files, for
## the tests of showing another pilot's base in it (#3293). A base script, so
## each of them keeps under the 300-line limit.

const Check: GDScript = preload("res://acceptance/checks/base_card_shown_check.gd")
const ASK: GDScript = preload("res://acceptance/checks/launch_ask_check.gd")
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const PROFILE_PATH: String = "user://t3293_profile.json"
const FITTING_PATH: String = "user://t3293_fitting.json"
const SAVE_PATH: String = "user://t3293_run.json"
const PATHS: Array[String] = [PROFILE_PATH, FITTING_PATH, SAVE_PATH]
const HAND: Vector3 = Vector3(0.2, -0.35, -0.3)

var _main: Node = null
var _hub: HubWiring = null


## Opens the base on comfort preset `preset` for a pilot with three miners, a
## gun on the ship, a run that waits and enough banked to build with; "" once
## the arrival's fade is clear.
func _open(preset: int, open_now: bool = true) -> String:
	AcceptanceDrawnBase.remove_scratch(PATHS)
	_main = (load("res://main.tscn") as PackedScene).instantiate()
	_main.get_node("XRRig").call("build")
	_main.call("_ready")
	_hub = _main.get("hub")
	var run: RunWiring = RunWiring.new(12345, ProfileStore.new(PROFILE_PATH), func() -> int: return 77)
	run.ship.fittings = FittingStore.new(FITTING_PATH)
	run.saves = RunSaveStore.new(SAVE_PATH)
	run.saves.save(ASK._suspended())
	run.profile.bank({"scrap_alloy": 30, "cell_salts": 30, "circuit_shards": 30})
	run.profile.crafted.append("needle_gun")
	for i: int in 3:
		run.profile.crew.append({Profile.CREW_ID: "crew-%d" % (i + 1), Profile.CREW_ROLE: run.roles.ids[i], Profile.CREW_RANK: 1})
	run.profile.story_seed = 5
	run.profile.stats.runs_won = 2
	run.profile.stats.runs_started = 3
	run.store.save(run.profile)
	var fitted: Fitting = Fitting.new()
	fitted.primary = ["needle_gun", ""]
	run.ship.fittings.save(fitted)
	(_main.get("level_start") as LevelStart).run = run
	(_main.get("level_start") as LevelStart).comfort.set_preset(preset)
	if not _hub.open_for(run):
		return "the base did not open"
	if not open_now:
		return ""
	_hub.room.crowd.settle()  # This scene is in no tree, so its miners are not drawn by themselves.
	return ROOM_CHECK.wait_for_arrival(_main, _hub)


func _done(problem: String) -> String:
	if _hub.is_open():
		_hub.close()
	_main.free()
	AcceptanceDrawnBase.remove_scratch(PATHS)
	return problem


func _card(miners: int = Check.MINERS) -> BaseCard:
	return Check.made_up(_hub.run.roles, miners)


## Goes to the base of `card`, or home with null; "" once the fade is clear.
func _go(card: BaseCard) -> String:
	return Check.change(_main, _hub, card, {}, "")


## Stands the pilot as he comes through the hatch, with it chosen.
func _at_the_dock() -> void:
	_hub.stations.choose_stop(_hub.stations.ids.find(HubDock.STATION))
	_hub.hop.arrive()
	_hub.stations.redraw()
	for frame: int in 3:
		_frame()


## One frame with the stick, A or the aim as given.
func _frame(stick: Vector2 = Vector2.ZERO, confirm: bool = false) -> void:
	AcceptanceAimProbe.frame(_main, _hub.aiming.hand(), stick, confirm)


## A pressed and let go.
func _press() -> void:
	_frame(Vector2.ZERO, true)
	_frame()


## Points the hand at `target` (room space) from where the pilot stands.
func _aim(target: Vector3) -> void:
	var from: Vector3 = _hub.room.pilot_eye * HAND
	AimHand.script_pose(_hub.aiming.rig, _hub.aiming.hand(), _hub.room.transform * AcceptanceAimProbe.aim(from, target), true)


static func _bytes() -> Array[PackedByteArray]:
	var out: Array[PackedByteArray] = []
	for path: String in PATHS:
		out.append(FileAccess.get_file_as_bytes(path))
	return out


## Everything of the base that a visit draws anew, to compare it before and after.
func _seen() -> Dictionary:
	var mounts: HubShipMounts = HubShipMounts.of(_hub.room)
	var fitted: Dictionary = {}
	for slot: String in mounts.pieces:
		fitted[slot] = [mounts.piece_items[slot], mounts.pieces[slot].visible, mounts.pieces[slot].transform]
	var signs: Dictionary = {}
	for id: String in _hub.stations.ids:
		signs[id] = [_hub.stations.signs.sign_of(id).text, _hub.stations.signs.sign_of(id).visible]
	return {"roles": _hub.room.crowd.shown_roles.duplicate(), "ranks": _hub.room.crowd.shown_ranks.duplicate(),
		"stories": _hub.stories.told.duplicate(), "ship": fitted, "log": _hub.stations.billboard.shown.duplicate(true),
		"door": _hub.stations.door.shown.duplicate(true), "signs": signs, "texts": _hub.stations.texts(),
		"crew": _hub.stations.board_view("crew").items.keys(), "ids": _hub.stations.ids.duplicate(),
		"chosen": _hub.stations.chosen_id(), "in_use": _hub.stations.in_use, "eye": _hub.hop.eye(), "at": _hub.hop.at}
