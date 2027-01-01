class_name AcceptanceBaseMate
extends RefCounted

## A second whole pilot for a check at the home base (#3338; COOP-7, COOP-8, MP-1, DEV-6):
## a base with a Co-op station and a save of its own, without a room, that joins the
## scene's lobby over 127.0.0.1, says where he stands, deals, and flies the launch.
## His fitting stays in memory and his announcement goes nowhere.

const LOCAL: String = "127.0.0.1"
## His lobby id: the first to join a host.
const ID: int = 2
## Where his hands are from his head.
const HAND: Vector3 = Vector3(0.25, -0.45, -0.15)
## Longer than an approval has to wait after the other's change, and than a list asked for
## again (`CoopLobbyDealTable.ASK_GAP_S`).
const PAUSE_FRAMES: int = 100
## More frames than a message between the two takes, a change of base or a launch.
const FRAMES_MAX: int = 3000

var hub: HubWiring = HubWiring.new()
var level_start: LevelStart = LevelStart.new()
## The level flown now; null at the base.
var session: LocalSession = null
## Whose base he is in, by lobby id, and where his head is there.
var base_id: int = ID
var head: Transform3D = Transform3D()

var _world: Node3D = Node3D.new()


## A pilot whose run `run_seed` waits at his base, with the save in `profile_file`.
func _init(run_seed: int, profile_file: String) -> void:
	level_start.run = RunWiring.new(run_seed, ProfileStore.new(profile_file), func() -> int: return run_seed)
	hub.level_start = level_start
	hub.coop = CoopStation.new(hub.coop_ship)
	hub.coop.server_address = ""
	hub.coop.beacon_address = LOCAL
	hub.coop.beacon_port = 9
	hub.open_for(level_start.run)


func profile() -> Profile:
	return level_start.run.profile


func join(port: int) -> String:
	return hub.coop.press("%s%s:%d" % [CoopStationRows.JOIN_LAN, LOCAL, port])


## One frame: at the base he stands where he is, and a launch flies at once.
func step() -> void:
	if not hub.is_open():
		if session != null:
			session.advance(ShipState.TICK_DT)
		return
	if hub.coop.lobby != null:
		hub.coop.lobby.poses.stand(0 if base_id == hub.coop.lobby.my_id else base_id, head,
			head * Transform3D(Basis(), HAND * Vector3(-1.0, 1.0, 1.0)), head * Transform3D(Basis(), HAND))
	hub.step_coop(ShipState.TICK_DT)
	if level_start.coop != null:
		hub.launch()
		session = level_start.fresh_session(_world, ShipInputSource.new())


## Frames of the scene and this pilot until `done`; false if it never is.
func fly(base: AcceptanceDrawnBase, done: Callable) -> bool:
	for frame: int in FRAMES_MAX:
		if done.call():
			return true
		step()
		AcceptanceBaseWalk._frame(base.runner.main, {}, Vector2.ZERO)
		OS.delay_usec(300)
	return false


func pause(base: AcceptanceDrawnBase) -> void:
	var left: Array[int] = [PAUSE_FRAMES]
	fly(base, func() -> bool:
		left[0] -= 1
		return left[0] < 0)


## Presses the rows of `actions` at the scene's transfer terminal with the stick and A; ""
## or the one it lacks.
func tell(base: AcceptanceDrawnBase, actions: Array[String]) -> String:
	for action: String in actions:
		if not AcceptanceBaseWalk.press_in_station(base.runner.main, base.hub, row(HubTransfer.STATION, action)):
			return "no row does \"%s\": %s" % [action, base.hub.text.lines()]
		step()
	return ""


## What the row that does `action` at a station of the lobby is selected as.
static func row(station: String, action: String) -> Dictionary:
	return {"action": HubText.ACTION_OUTSIDE, "station": station, "do": action}


## Whether the list at this pilot's terminal is the one at `other`'s.
func reads_as(other: HubWiring) -> bool:
	var mine: CoopLobbyDeal = hub.transfer.list()
	var theirs: CoopLobbyDeal = other.transfer.list()
	return mine != null and theirs != null and mine.own.same_as(theirs.others) and theirs.own.same_as(mine.others)


func stop() -> void:
	for each: CoopFlight in [level_start.coop, level_start.coop_flown]:
		if each != null:
			each.stop()
	if hub.is_open():
		hub.close()
	hub.coop.stop()
	if hub.panel != null:
		hub.panel.free()
		hub.panel = null
	if is_instance_valid(_world):
		_world.free()
