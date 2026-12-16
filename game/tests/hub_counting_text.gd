extends HubText

## A hub text that counts what the stations ask it to draw, for
## `test_hub_walk_row_draw.gd` (#2463): a station's drawing, and the room's
## shared pictures (the Logbook billboard, the hangar door, the cradle ship's
## mounts), which `HubStations` draws whatever station is in use.

var drawings: int = 0
var shared: int = 0


func drawing() -> Dictionary:
	drawings += 1
	return super()


func log_board() -> Dictionary:
	shared += 1
	return super()


func door() -> Array[Dictionary]:
	shared += 1
	return super()


func ship_mounts() -> Dictionary:
	shared += 1
	return super()
