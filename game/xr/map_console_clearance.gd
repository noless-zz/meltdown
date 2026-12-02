class_name MapConsoleClearance
extends RefCounted

## Whether the map in its cockpit place keeps clear of everything the built
## cockpit draws (#1712, GFX-2, CMF-8): every console plate, bar, icon, caption
## and number (`ConsoleBoxes`), every read-out's plate even while it is hidden
## (the countdown shows only in a meltdown), and every frame piece (ledge,
## pillars, rim, dash boxes and knobs). The owner asked for a larger dash map;
## this is what keeps a larger one off the read-outs.
##
## `MapPanelClearance` judges the map against the window, the shell, the panel
## and each instrument's centre point; this adds the drawn shapes. Both measure
## the map by the sphere round its cube, seen from the eye, with the same gap.
## Reads the frame's nodes only and changes nothing (ARC-3, CMF-6).

## The frame's parts that are solid pieces the map must not hide or sit behind.
const PARTS: Array[String] = ["Ledge", "Pillars", "Rim", "Dash", "Knobs"]


## The first thing in `frame` a map of cube edge `edge_m` at `centre` (frame
## space) would cover, or "" when it covers nothing.
static func problem(frame: CockpitFrame, centre: Vector3, edge_m: float) -> String:
	var map: Rect2 = MapPanelClearance.map_rect(centre, edge_m).grow(MapPanelClearance.GAP_DEG)
	for box: Dictionary in ConsoleBoxes.boxes(ConsoleGauges.of_frame(frame), ConsoleReadouts.of_frame(frame)):
		if ConsoleBoxes.shared(map, box["rect"]):
			return "map %s overlaps %s %s" % [_text(map), box["owner"], box["part"]]
	for readout: CockpitReadout in frame.spec.readouts:
		if ConsoleBoxes.shared(map, readout.seen_rect()):
			return "map %s overlaps %s plate" % [_text(map), readout.id]
	for instrument: CockpitInstrument in frame.spec.instruments:
		if ConsoleBoxes.shared(map, instrument.seen_rect()):
			return "map %s overlaps %s plate" % [_text(map), instrument.id]
	for part: String in PARTS:
		var pieces: Array[Transform3D] = frame.instance_transforms(part)
		for index: int in pieces.size():
			if ConsoleBoxes.shared(map, piece_rect(pieces[index])):
				return "map %s overlaps %s piece %d" % [_text(map), part, index]
	return ""


## The first thing `frame` draws over its own mount's map, or "".
static func mount_problem(frame: CockpitFrame) -> String:
	var mount: CockpitMapMount = frame.spec.map_mount
	return problem(frame, mount.spot(), mount.size_m)


## The yaw/pitch box, degrees, round the corners of a unit box placed by `placed`.
static func piece_rect(placed: Transform3D) -> Rect2:
	var rect: Rect2 = Rect2()
	var corners: Array[Vector3] = CockpitGeometry.corners(placed, true)
	for index: int in corners.size():
		var seen: Vector2 = CockpitGeometry.yaw_pitch(corners[index])
		rect = Rect2(seen, Vector2.ZERO) if index == 0 else rect.expand(seen)
	return rect


static func _text(rect: Rect2) -> String:
	return "yaw %.1f..%.1f, pitch %.1f..%.1f" % [rect.position.x, rect.end.x, rect.position.y, rect.end.y]
