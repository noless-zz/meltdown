class_name HubTavernHallSpec
extends RefCounted

## The `hall` block of `res://view/hub_tavern_crowd.json` (#2536, part of
## #2520; CRW-1, CRW-2, PRF-1, PRF-2, PRF-4, ARC-4): how a full tavern hall is
## drawn inside the frame budget.
##
##     "hall": {"max_miners", "max_draw_calls", "near_m", "max_near",
##              "reload_step_m", "instances_per_frame", "stand_in": [piece, ...]}
##
## `max_miners` caps the figures shown, whatever the crew; it is the number to
## lower if `m6/tavern_crowd_frames` fails on the headset. A miner within
## `near_m` of the viewer, among the first `max_near` of them in crew order, is
## drawn as the full figure; every other one as the `stand_in`, a few pieces in
## the figure's own format (`HubTavernCrowdSpec.piece`), so the far miners keep
## their role colour, height and seat without the full figure's vertices. The
## crowd is re-split when the viewer has moved `reload_step_m` since the last
## split. `max_draw_calls` bounds the crowd's draw calls at any crew size.
## `instances_per_frame` bounds the figures and stand-ins written in one frame
## (#2584): seating the crew and each split are spread over the frames after
## them, so neither opening the base nor walking back from a station writes a
## full hall in one frame. It is at least 2, the two instances one miner's
## crossing writes together (`HubTavernCrowdWrites`).
## Presentation only (ARC-3, MP-2).

const KEYS: Array[String] = ["max_miners", "max_draw_calls", "near_m", "max_near", "reload_step_m", "instances_per_frame",
	"stand_in"]
const RANGES: Dictionary = {
	"max_miners": [0.0, 2000.0], "max_draw_calls": [1.0, 60.0], "near_m": [0.0, 50.0],
	"max_near": [0.0, 2000.0], "reload_step_m": [0.1, 10.0], "instances_per_frame": [2.0, 2000.0],
}
const MAX_STAND_IN_PIECES: int = 8

var max_miners: int = 0
var max_draw_calls: int = 1
var near: float = 0.0
var max_near: int = 0
var reload_step: float = 1.0
var instances_per_frame: int = 2
## Each piece as `HubTavernCrowdSpec.pieces` holds them.
var stand_in: Array[Dictionary] = []


## Reads `raw` with `crowd`'s paints already read; returns why it was refused, or "".
func read(raw: Variant, crowd: HubTavernCrowdSpec) -> String:
	var problem: String = HubTavernCrowdSpec._unknown_or_missing(raw, KEYS, "hall.")
	for key: String in RANGES:
		problem = problem if problem != "" else MinerLook.check_number("hall." + key, raw[key], RANGES[key])
	if problem != "":
		return problem
	max_miners = int(raw["max_miners"])
	max_draw_calls = int(raw["max_draw_calls"])
	near = float(raw["near_m"])
	max_near = int(raw["max_near"])
	reload_step = float(raw["reload_step_m"])
	instances_per_frame = int(raw["instances_per_frame"])
	if max_draw_calls < 2:
		return "\"hall.max_draw_calls\" must be at least 2: the near figures and the far stand-ins are one each"
	var pieces: Variant = raw["stand_in"]
	if typeof(pieces) != TYPE_ARRAY or (pieces as Array).is_empty() or (pieces as Array).size() > MAX_STAND_IN_PIECES:
		return "\"hall.stand_in\" must be a list of 1 to %d pieces" % MAX_STAND_IN_PIECES
	for i: int in (pieces as Array).size():
		var read_piece: Variant = crowd.piece(pieces[i], "hall.stand_in[%d]." % i)
		if read_piece is String:
			return read_piece
		stand_in.append(read_piece)
	return ""
