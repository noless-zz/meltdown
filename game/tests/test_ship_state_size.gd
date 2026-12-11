extends RefCounted

## Keeps `core/ship_state.gd` under 260 lines (#2120), since the hold (LOT-4)
## and co-op state (M5) both add to the ship, and checks that the constants
## and fields moved to `ShipStateFields` are still reached through
## `ShipState`. A file of its own so `test_ship_state.gd` keeps its tests as
## they were.

const MAX_LINES: int = 260
const PATH: String = "res://core/ship_state.gd"


func test_ship_state_stays_under_260_lines() -> String:
	var text: String = FileAccess.get_file_as_string(PATH)
	if text == "":
		return "could not read %s" % PATH
	var lines: int = text.split("\n").size()
	if text.ends_with("\n"):
		lines -= 1
	if lines > MAX_LINES:
		return "%s is %d lines, over %d" % [PATH, lines, MAX_LINES]
	return ""


func test_ship_state_still_answers_for_its_fields() -> String:
	var ship: ShipState = ShipState.new()
	if not (ship is ShipStateFields):
		return "ShipState no longer extends ShipStateFields"
	if ShipState.TICK_RATE != 60 or ShipState.TICK_DT != 1.0 / 60.0:
		return "the tick constants are not reached through ShipState"
	if ShipState.HOLD_CAPACITY != 1 or ShipState.MIN_WALL_RESTITUTION != 0.05:
		return "the hold and bounce constants are not reached through ShipState"
	if ship.hull != ship.max_hull or ship.shield != ship.max_shield \
			or ship.energy != ship.max_energy:
		return "a new ship does not start with full pools"
	if ship.gun_direction != LookAim.NOSE or not ship.headlight_on:
		return "a new ship's gun or headlight does not start as before"
	# The slot aliases still pass through to the weapons holder.
	var ids: Array[String] = ["a", "b"]
	ship.primary_ids = ids
	if ship.weapons.primary_ids != ids:
		return "primary_ids no longer writes through to ShipWeapons"
	return ""


func test_snapshot_still_copies_every_field() -> String:
	var ship: ShipState = ShipState.new()
	ship.step(Vector3(0.0, 0.0, -1.0), Vector3(0.1, 0.0, 0.0), true)
	ship.apply_damage(70.0)
	ship.hold = ["part"] as Array[String]
	ship.headlight_on = false
	var copy: ShipState = SessionSnapshots.ship(ship)
	if copy.state_hash() != ship.state_hash():
		return "a snapshot of the ship no longer hashes like the ship"
	return ""
