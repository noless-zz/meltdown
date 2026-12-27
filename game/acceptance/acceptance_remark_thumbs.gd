class_name AcceptanceRemarkThumbs
extends RefCounted

## Leans on the sticks while a check's remark records (#3154, PLT-5, CMF-8,
## DEV-7), for `acceptance/checks/remark_check.gd`: every waiting frame both
## sticks are pushed and A is held through the scene's own `apply_controls`, as
## thumbs lying on them do. Nothing may move until the remark has ended and the
## sticks were let go; pushed again after that they must move the pilot, so the
## check cannot pass because the sticks led nowhere.
##
## In the mine the step's session stays on the replay's last tick, so no frame
## is advanced: what counts is the input the scene hands the simulation. At the
## base frames are advanced, and what counts is where the pilot stands and
## faces and which station is chosen or in use. Walking needs presets 2 to 4.

const FRAME: float = AcceptanceBaseWalk.FRAME
const PUSH: Dictionary[String, Vector2] = {"left_stick": Vector2(0.0, 1.0), "right_stick": Vector2(1.0, 0.0)}
## Frames of pushing after the remark that must move the pilot.
const AFTER_FRAMES: int = 20

var main: Node = null
## The open base to watch, or null in the mine.
var hub: HubWiring = null
## What moved during the remark or stood still after it, or "".
var problem: String = ""
## Frames pushed while the remark recorded.
var pushed_frames: int = 0

var _before: String = ""


func _init(p_main: Node, p_hub: HubWiring = null) -> void:
	main = p_main
	hub = p_hub
	_frame(false)
	_before = _state()


## One waiting frame with the thumbs on the sticks and A.
func push() -> void:
	_frame(true, true)
	pushed_frames += 1
	_expect_still("while the remark recorded")


## Once the remark was kept: still held, then let go, then pushed again.
func finish() -> void:
	_frame(true, true)
	_expect_still("as the remark ended with the sticks still held")
	_frame(false)
	for _again: int in AFTER_FRAMES:
		_frame(true)
	if problem == "" and _state() == _before:
		problem = "the sticks still move nothing after the remark: %s" % _before
	_frame(false)


func _expect_still(when: String) -> void:
	var now: String = _state()
	if problem == "" and now != _before:
		problem = "the thumbs moved something %s: %s, before it %s" % [when, now, _before]


func _frame(pushed: bool, a_held: bool = false) -> void:
	var values: Dictionary = ControllerSampler.idle_values()
	if pushed:
		values.merge(PUSH, true)
	if a_held:
		values["buttons"] = AcceptanceBaseWalk.A.duplicate()
	main.call("apply_controls", values)
	if hub != null:
		main.call("advance_frame", FRAME)


## What the thumbs could change, as text to compare and to report.
func _state() -> String:
	if hub == null:
		var input: ShipInput = (main.get("input_source") as LatestInputSource).latest_input()
		return "thrust %s, turn %s, afterburner %s" % [input.thrust_q, input.turn_q, input.afterburner]
	var walk: BaseWalk = hub.hop.walk
	return "standing at %s facing %.2f, station %s, in use '%s'" % [walk.position, walk.facing_deg,
		hub.stations.highlighted_id(), hub.stations.in_use]
