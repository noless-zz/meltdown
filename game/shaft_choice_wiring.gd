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
## behind the fade (CMF-8). Comfort settings are never changed; only the
## preset's number is read, to pick the dig scene's still hangar and whether
## the pointed shaft's object moves (#2656). It sits beside `main.gd` because it reads `RunWiring`.
##
## Each shaft is drawn as a thing with gauges from `ShaftPanelShapes` (#1320),
## and pointing the aiming hand's controller at a shaft or row highlights it, as
## at the hub's stations (`AimHand`: the left one in left-handed mode, #1470); that hand's
## stick still steps and its lower button still confirms (A, or X when left-handed, #1496). It is
## presentation only: the shafts' rules and data are not read from here.
##
## In co-op (#2391, `CoopRun`) the team votes (decision record 0024, #3151): a
## confirm is this pilot's vote, held for the team (`RunWiring.holds`), so it
## plays the select sound, not the refusal, and the panel stays open, so the vote
## can be changed. Every panel closes as on a confirm once the team's choice is
## made (`chosen_elsewhere`).
##
## A co-op panel shows the votes and the seconds left (#3155, `ShaftVoteShown`),
## and then how the shaft was taken for a moment (`naming`, `ShaftTakenShown`).
##
## A run with a save store gets one more row after the shafts, "Suspend run"
## (#1107, RUN-8, `RunSuspend`): confirming it saves the run and answers the
## restart too, and `HubWiring.open_after` then opens the hub instead of a level.
## A co-op team's panel has a row of its own there (#3210, `CoopSuspendRow`).
##
## Pointing, choosing, a refused press and leaving play sounds from the panel
## (`ShaftChoiceSounds`, #1455), presentation only like the panel itself.
##
## The carrier's dig plays before the panel shows and behind it (#1959,
## `ShaftChoiceDig`); until it has played its least time no press is taken.

var look: Dictionary = ShaftPanelLook.load_file()
## How the shafts are drawn; a refused file leaves today's text rows.
var shapes: ShaftPanelShapes = ShaftPanelShapes.load_file()
## The suspend row's words (`data/run/suspend.json`).
var suspend_words: Dictionary = RunSuspend.words()
## Under the rig origin once `attach` has run, null before.
var panel: ShaftPanel = null
## The co-op host's row that suspends the team's run.
var team_row: CoopSuspendRow = CoopSuspendRow.new()
## The open panel's model; null while closed.
var model: ShaftPanelModel = null
## Under the panel once `attach` has run, null before.
var sounds: ShaftChoiceSounds = null

## The hand whose aim picks the shaft (#1470); its rig is set by `attach`.
var aiming: AimHand = AimHand.new()
## The carrier's dig before and behind the panel (#1959); under the rig once `attach` has run.
var dig: DigScene:
	get:
		return _dig.scene
	set(value):
		_dig.scene = value
## Read for the preset's number only; null counts as preset 1, the still one.
var comfort: ComfortWiring = null

var _actions: Dictionary = {}
var _dig: ShaftChoiceDig = ShaftChoiceDig.new()
var _taken: ShaftTakenShown = ShaftTakenShown.new()


## Hangs the panel under `rig`. Calling it again adds nothing.
func attach(rig: Node3D) -> void:
	if panel != null or rig == null:
		return
	panel = ShaftPanel.new(look, shapes)
	rig.add_child(panel)
	sounds = ShaftChoiceSounds.new()
	panel.add_child(sounds)
	_dig.attach(rig)
	aiming.rig = rig


func is_open() -> bool:
	return model != null


## True once the panel is open and the dig before it has played its least
## time, so the shafts show and a press is taken.
func choosing() -> bool:
	return is_open() and not _dig.before_panel and not naming()


## True while only how the shaft was taken still shows: the choice is made
## and its level is being built or flown (#2921).
func naming() -> bool:
	return _taken.showing()


## Opens the panel on `run`'s offer after an escape with `collected` picked up
## and `rescued` miners aboard (#1032). False, opening nothing, when the run
## has no choice due.
func open(run: RunWiring, collected: Dictionary, rescued: int = 0) -> bool:
	var offered: Array[String] = run.escape_for_choice(collected, rescued) if run != null else []
	if offered.is_empty():
		return false
	model = ShaftPanelModel.build(offered, run.shafts, look, shapes)
	model.place = ShaftPanelProgress.place_of(run.state)  # Level N of M between flights (#2371).
	if run.saves != null:
		model.add_row(RunSuspend.ROW_KIND, suspend_words["row_text"], suspend_words["detail_text"])
	elif run is CoopRun:
		team_row.open(model, run as CoopRun)
	_actions = {}
	_dig.open(run)
	if sounds != null and not _dig.before_panel:
		sounds.opened()
	return true


## The comfort preset's number, 1 without a comfort wiring.
func preset_number() -> int:
	return comfort.number if comfort != null else 1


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
	if naming():
		_keep_naming(head_point, xr_running, 0.0 if paused else delta_seconds)
		return false
	var revealed: bool = false
	if _dig.before_panel:
		_dig_first(paused, head_point, delta_seconds)
		if _dig.before_panel:
			return false
		revealed = true  # The dig has played: the panel shows this frame and takes presses from the next.
	var before: int = model.highlight
	var kind: String = ""
	var taken: bool = false
	var heard: bool = false  # The co-op row took the press, and the panel stays (#3210).
	var team: CoopRun = run as CoopRun
	if not paused and not model.settled and not _actions.is_empty():  # No frame read since opening: nothing pressed yet.
		kind = model.update(_actions)
		if kind == RunSuspend.ROW_KIND and team != null:
			heard = team_row.press(model)
		elif kind != "" and run != null:
			taken = RunLevelEnd.suspend(run) if kind == RunSuspend.ROW_KIND else run.choose(kind)
	if not taken and run != null and run.chosen_elsewhere():
		taken = true  # The co-op team's choice is made (#2391, #3151): this panel closes as on a confirm.
	if not taken and panel != null:
		panel.transform = head_point
		if not paused and not model.settled:
			_point()
	team_row.follow(model)
	if not revealed:
		_dig.show(0.0 if paused else delta_seconds, preset_number(), model.place)
	if sounds != null:
		if not taken and run != null and (heard or run.holds(kind)):  # A vote (#3151): a select, not a refusal.
			sounds.hear(before, model.highlight, "", false, delta_seconds)
			sounds.play(ShaftSoundTable.SELECT)
		else:
			sounds.hear(before, model.highlight, kind, taken, delta_seconds)
	if taken:
		if team == null or not _name_the_taken(team, head_point, xr_running):
			close()
		return true
	if team != null:
		ShaftVoteShown.follow(model, team, look["picks"])
	if panel != null:
		panel.show_model(model, xr_running)
		panel.play(0.0 if paused else delta_seconds, preset_number())
	return false


## Marks the shaft `team` took and says how. False, showing nothing, when
## `ShaftVoteShown.settle` has nothing to say.
func _name_the_taken(team: CoopRun, head_point: Transform3D, xr_running: bool) -> bool:
	if not _taken.start(model, team, look["picks"]):
		return false
	_dig.finish()  # It moves, so it would freeze in view while the level is built (#1980).
	_keep_naming(head_point, xr_running, 0.0)
	return true


## One frame of the panel that only says how the shaft was taken; closes it once its time is up.
func _keep_naming(head_point: Transform3D, xr_running: bool, seconds: float) -> void:
	if not _taken.keep(model, panel, head_point, xr_running, seconds):
		close()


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


## One frame of the dig before the panel shows: the panel stays hidden and
## every press is dropped. Once the dig has played its least time the panel takes
## the next frame's controls, and a button held through the dig is not taken as
## a confirm.
func _dig_first(paused: bool, head_point: Transform3D, delta_seconds: float) -> void:
	_dig.show(0.0 if paused else delta_seconds, preset_number(), model.place, head_point)
	_actions = {}
	if panel != null:
		panel.show_model(null, false)
	if _dig.played() and sounds != null:
		sounds.opened()


func close() -> void:
	model = null
	_actions = {}
	_taken.stop()
	team_row.close()
	_dig.close()
	if panel != null:
		panel.show_model(null, false)
