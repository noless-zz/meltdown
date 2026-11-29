class_name ShaftChoiceWiring
extends RefCounted

## Joins a run's shaft choice to the shaft panel (#990, RUN-1, CRF-7, CMF-8,
## ARC-3, MP-2). `EscapeEndWiring` opens it on the escape screen's press after a
## level that is not the run's last: `RunWiring.escape_for_choice` moves the run
## on and hands back the offer, and the panel shows it in front of the pilot.
##
## While it is open it takes the controls as the dev menu does (decision record
## 0009): the frame's values reach the rest of `main.gd` idle, so the ship gets
## neutral input, and the right stick and A drive `ShaftPanelModel` through the
## dev menu's named actions (`DevMenuWiring.actions`). The flat build therefore
## uses the dev menu's keys: the arrows and F, the key that presses A (decision
## record 0013). While the session is paused the panel holds still and takes
## no action.
##
## A confirm calls `RunWiring.choose` and answers the restart that flies the
## chosen shaft's level; the view stays dark until then, so the level changes
## behind the fade (CMF-8). Comfort settings are neither read nor changed. It
## sits beside `main.gd` because it reads `RunWiring`.
##
## Each shaft is drawn as a thing with gauges from `ShaftPanelShapes` (#1320),
## and pointing the aiming hand's controller at a shaft or row highlights it, as
## at the hub's stations (`AimHand`: the left one in left-handed mode, #1470); that hand's
## stick still steps and its lower button still confirms (A, or X when left-handed, #1496). It is
## presentation only: the shafts' rules and data are not read from here.
##
## A run with a save store gets one more row after the shafts, "Suspend run"
## (#1107, RUN-8, `RunSuspend`): confirming it saves the run and answers the
## restart too, and `HubWiring.open_after` then opens the hub instead of a level.
##
## Pointing, choosing, a refused press and leaving play sounds from the panel
## (`ShaftChoiceSounds`, #1455), presentation only like the panel itself.

var look: Dictionary = ShaftPanelLook.load_file()
## How the shafts are drawn; a refused file leaves today's text rows.
var shapes: ShaftPanelShapes = ShaftPanelShapes.load_file()
## The suspend row's words (`data/run/suspend.json`).
var suspend_words: Dictionary = RunSuspend.words()
## Under the rig origin once `attach` has run, null before.
var panel: ShaftPanel = null
## The open panel's model; null while closed.
var model: ShaftPanelModel = null
## Under the panel once `attach` has run, null before.
var sounds: ShaftChoiceSounds = null

## The hand whose aim picks the shaft (#1470); its rig is set by `attach`.
var aiming: AimHand = AimHand.new()

var _actions: Dictionary = {}


## Hangs the panel under `rig`. Calling it again adds nothing.
func attach(rig: Node3D) -> void:
	if panel != null or rig == null:
		return
	panel = ShaftPanel.new(look, shapes)
	rig.add_child(panel)
	sounds = ShaftChoiceSounds.new()
	panel.add_child(sounds)
	aiming.rig = rig


func is_open() -> bool:
	return model != null


## Opens the panel on `run`'s offer after an escape with `collected` picked up
## and `rescued` miners aboard (#1032). False, opening nothing, when the run
## has no choice due.
func open(run: RunWiring, collected: Dictionary, rescued: int = 0) -> bool:
	var offered: Array[String] = run.escape_for_choice(collected, rescued) if run != null else []
	if offered.is_empty():
		return false
	model = ShaftPanelModel.build(offered, run.shafts, look, shapes)
	if run.saves != null:
		model.add_row(RunSuspend.ROW_KIND, suspend_words["row_text"], suspend_words["detail_text"])
	_actions = {}
	if sounds != null:
		sounds.opened()
	return true


## Once per frame, after the dev menu, with the sampled `values`. Returns them
## unchanged while closed, idle but for the menu button while open.
func read(values: Dictionary) -> Dictionary:
	if not is_open():
		return values
	_actions = DevMenuWiring.actions(values, aiming.hand())
	return DevMenuWiring.neutral(values)


## Once per frame after the ticks, while open, `delta_seconds` after the last.
## Returns true on the frame a confirmed shaft is taken and its level should
## fly, or the run is suspended.
func update(run: RunWiring, paused: bool, head_point: Transform3D, xr_running: bool,
		delta_seconds: float = 0.0) -> bool:
	if not is_open():
		return false
	var before: int = model.highlight
	var kind: String = ""
	var taken: bool = false
	if not paused and not _actions.is_empty():  # No frame read since opening: nothing pressed yet.
		kind = model.update(_actions)
		if kind != "" and run != null:
			taken = run.suspend() if kind == RunSuspend.ROW_KIND else run.choose(kind)
	if not taken and panel != null:
		panel.transform = head_point
		if not paused:
			_point()
	if sounds != null:
		sounds.hear(before, model.highlight, kind, taken, delta_seconds)
	if taken:
		close()
		return true
	if panel != null:
		panel.show_model(model, xr_running)
	return false


## Hands the model the entry the aiming hand points at, in the panel's space;
## a controller that is not tracked points at nothing.
func _point() -> void:
	var held: Dictionary = aiming.pose()
	if not bool(held["tracked"]) or model == null:
		return
	var radius: float = shapes.lengths.get("point_radius_m", 0.0) if shapes.error == "" else 0.0
	model.point(point_in(panel, held["aim"], radius))


## The kind of `panel`'s entry that an aim at `aim` (in the panel's parent's
## space) points at, within `radius`; "" for none.
static func point_in(shown: ShaftPanel, aim: Transform3D, radius: float) -> String:
	var to_panel: Transform3D = shown.transform.affine_inverse()
	return HubStations.pick(to_panel * aim.origin, to_panel.basis * -aim.basis.z, shown.entry_points(), radius)


func close() -> void:
	model = null
	_actions = {}
	if panel != null:
		panel.show_model(null, false)
