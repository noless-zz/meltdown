class_name HubFitDialog
extends Node3D

## The small dialog over a pin of the cradle ship (#3089, CRF-4, CRF-5, CMB-1,
## CRW-2; the owner: "Fitting still has a screen and no a dialog over the pin
## with the replacement module and comperisance between them"). It is all the
## Fitting Bay shows besides the ship: what the pin holds, or, with the pin
## chosen, what is fitted beside its replacement, each number marked better or
## worse by the shape and colour the cockpit's drop comparison uses
## (`DropCompareLook`), with the station template's button words at its foot. A
## thin line ties it to its pin; words no pin stands for stand over the ship.
##
## It stands over the pin, seen from the bay's eye, nearer than the ship so
## nothing hides it, and clear of every other pin shown; what fits floats under
## the pin (`HubFitFloat`). It hangs on `HubShipMounts` and draws the hub
## text's `drawing()` (`HubFitCompare`) and nothing else: it reads no profile,
## writes no simulation state (MP-2) and reads no comfort setting (ARC-3). Its
## words and marks are made once (PRF-1); how they are laid is `HubFitDialogLay`'s.

const NODE_NAME: String = "Dialog"
## The station whose work this is.
const STATION: String = HubFitBay.STATION
## How much larger than a station's screen at rest its words are, so that they
## read at the screens' angle from `HubFitFloat.AHEAD_M` away.
const GROW: float = 1.8
## Between a pin's edge and the dialog, degrees from the bay's eye.
const GAP_DEG: float = 1.5
## The line to the pin's width, metres.
const LINE_M: float = 0.006
## The pin whose place in the ship's middle the words of no pin stand over.
const SHIP_SLOT: String = "hull"

## The slot it stands over, or "" for the ship.
var slot: String = ""
var lay: HubFitDialogLay

var _mounts: HubShipMounts
var _line: MeshInstance3D


## The dialog hung on the mounts of `room`'s ship, or null before it was first drawn.
static func of(room: Node) -> HubFitDialog:
	var mounts: HubShipMounts = HubShipMounts.of(room)
	return mounts.get_node_or_null(NODE_NAME) as HubFitDialog if mounts != null else null


## Draws the dialog for `stations`, once `HubShipMounts.draw_in` hung the pins:
## the hub text's drawing with the bay in use, the bay's name while A would use
## it, nothing otherwise. `label` is the bay's name, `reason` why the last press
## was refused, `hand` the aiming hand. The stations call it on every redraw.
static func draw_in(stations: HubStationsBase, label: String, reason: String, hand: String, screen: Dictionary,
		template: Dictionary) -> void:
	var mounts: HubShipMounts = HubShipMounts.of(stations.room())
	if mounts == null:
		return
	var drawn: HubFitDialog = of(stations.room())
	if drawn == null:
		drawn = HubFitDialog.new(mounts, screen, HubRoom.LAYER_BIT)
		mounts.add_child(drawn)
	var confirm: String = HubStationCues.confirm_words(template, hand)
	var drawing: Dictionary = {}
	if stations.in_use == STATION and stations.hub.has_method("drawing"):
		drawing = stations.hub.call("drawing")
		var back: String = str(template["cue_back_text"])
		drawing["cues"] = "%s   %s" % [confirm, back] if drawing.get("press", false) else back
	elif stations.in_use == "" and stations.highlighted_id() == STATION:
		drawing = {"title": label, "cues": confirm}
	drawn.visible = drawing.has("title")
	if drawn.visible:
		var to_ship: Transform3D = HubScreenMeasure.in_space_of(mounts, stations.room()).affine_inverse()
		var eye: Vector3 = mounts.bay_eye if mounts.bay_eye != null else to_ship.origin
		drawn.show_drawing(drawing, reason, eye, to_ship.basis.get_scale().x)


func _init(mounts: HubShipMounts, screen: Dictionary, layers: int) -> void:
	name = NODE_NAME
	visible = false
	_mounts = mounts
	lay = HubFitDialogLay.new(screen, layers)
	add_child(lay)
	_line = HubFlat.box(Vector3.ZERO, Vector3.ONE, screen["frame_color"], layers, "Line")
	add_child(_line)


## Lays `drawing` (`HubFitCompare.drawing`, with its "cues") and `reason`, and
## stands it over its pin as seen from `eye`; `metre` is a room metre in the
## ship's space, which this hangs in.
func show_drawing(drawing: Dictionary, reason: String, eye: Vector3, metre: float) -> void:
	slot = str(drawing.get("slot", ""))
	lay.show_drawing(drawing, reason)
	var over: String = slot if _mounts.marks.has(slot) else SHIP_SLOT
	if not _mounts.marks.has(over):
		visible = false
		return
	var pins: Array[Vector3] = []
	for each: String in _mounts.marks:
		if each != over and _mounts.marks[each].visible:
			pins.append(_mounts.marks[each].position)
	var pin: Vector3 = _mounts.marks[over].position
	var radius: float = _mounts.mark_radius(true)
	lay.transform = place(pin, pins, radius, eye, lay.size_m * GROW, metre)
	lay.transform.basis = lay.transform.basis.scaled(Vector3.ONE * GROW)
	_line.visible = over == slot
	if _line.visible:
		_tie(lay.transform * Vector3(0.0, -lay.size_m.y * 0.5, 0.0), pin, LINE_M * metre)


## Where a dialog of `size` room metres stands over `pin` seen from `eye`, its
## +z to the eye, in their space, a room metre being `metre` there: its foot just
## over the pin, whose radius is `radius`, or over any of `others` it would cover.
static func place(pin: Vector3, others: Array[Vector3], radius: float, eye: Vector3, size: Vector2,
		metre: float) -> Transform3D:
	var at: Vector3 = seen(pin, radius, eye)
	var half: float = rad_to_deg(atan(size.x * 0.5 / HubFitFloat.AHEAD_M))
	var tall: float = rad_to_deg(atan(size.y * 0.5 / HubFitFloat.AHEAD_M)) * 2.0
	var foot: float = at.y + at.z + GAP_DEG
	var moved: bool = true
	while moved:  # Only ever up, past one more pin a time, so it ends.
		moved = false
		for other: Vector3 in others:
			var there: Vector3 = seen(other, radius, eye)
			var over: float = there.y + there.z + GAP_DEG
			if absf(wrapf(there.x - at.x, -180.0, 180.0)) < half + there.z and there.y - there.z < foot + tall and over > foot + 0.001:
				foot = over
				moved = true
	var turned: Basis = Basis(Vector3.UP, deg_to_rad(at.x)) * Basis(Vector3.RIGHT, deg_to_rad(foot + tall * 0.5))
	var away: float = minf(HubFitFloat.AHEAD_M * metre, eye.distance_to(pin) - HubFitFloat.BEFORE_PIN_M * metre)
	return Transform3D(turned.scaled(Vector3.ONE * metre), eye + turned * Vector3.FORWARD * away)


## Where a ball of `radius` at `at` is seen from `eye`: its yaw (left is more),
## its pitch and its radius, degrees.
static func seen(at: Vector3, radius: float, eye: Vector3) -> Vector3:
	var along: Vector3 = at - eye
	return Vector3(rad_to_deg(atan2(-along.x, -along.z)), rad_to_deg(asin(clampf(along.normalized().y, -1.0, 1.0))),
		rad_to_deg(atan(radius / maxf(along.length(), 0.001))))


## The words shown, top down.
func texts() -> Array[String]:
	return lay.texts() if visible else [] as Array[String]


## What is wrong with how the shown words read from the bay's eye in `room`, or
## "": letters under the look's `min_text_deg`, or a colour under its
## `min_contrast` against the dialog's own.
func problem(room: Node, look: Dictionary) -> String:
	if _mounts.bay_eye == null:
		return ""
	var eye: Vector3 = HubScreenMeasure.in_space_of(_mounts, room) * (_mounts.bay_eye as Vector3)
	for label: Label3D in lay.shown():
		var at: Transform3D = HubScreenMeasure.in_space_of(label, room)
		var cap: float = HubScreenMeasure.cap_height_m(label.font_size, label.pixel_size, look["cap_height_ratio"],
			at.basis.get_scale().y)
		var deg: float = HubScreenMeasure.angle_deg(cap, at.origin.distance_to(eye))
		if deg < float(look["min_text_deg"]):
			return "\"%s\" in the ship's dialog is %.2f deg, the least is %s" % [label.text, deg, look["min_text_deg"]]
		var ratio: float = HubScreenMeasure.contrast(label.modulate, look["screen_color"])
		if ratio < float(look["min_contrast"]):
			return "\"%s\" in the ship's dialog has contrast %.1f:1, under %s:1" % [label.text, ratio, look["min_contrast"]]
	return ""


## Stretches the line from `from` to `to`, `thick` wide.
func _tie(from: Vector3, to: Vector3, thick: float) -> void:
	var along: Vector3 = to - from
	var turn: Basis = Basis(Quaternion(Vector3.UP, along.normalized()))
	_line.transform = Transform3D(turn * Basis.from_scale(Vector3(thick, along.length(), thick)), (from + to) * 0.5)
