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
## In co-op (#2391, `CoopRun`) any player may pick (decision record 0019,
## #2700): the host's confirm is taken at once; a client's is held for the host
## (`RunWiring.holds`), so it plays the select sound, not the refusal, and the
## panel stays open. Every panel closes as on a confirm once the host takes a
## pick, its own or a joiner's (`chosen_elsewhere`).
##
## A co-op panel says on the card who picked (#2921, `ShaftPanelPicks`). A pick
## held for the host reads as waiting. A taken one is named for `taken_seconds`,
## and nothing waits for that: the restart is answered at once, the dig is put
## away as before, and the still panel stays up over the dark while the level is
## built (`naming`). Whatever of the time the build has not used runs after it;
## then the panel closes and the fade in starts. A solo panel closes at once.
##
## A run with a save store gets one more row after the shafts, "Suspend run"
## (#1107, RUN-8, `RunSuspend`): confirming it saves the run and answers the
## restart too, and `HubWiring.open_after` then opens the hub instead of a level.
##
## Pointing, choosing, a refused press and leaving play sounds from the panel
## (`ShaftChoiceSounds`, #1455), presentation only like the panel itself.
##
## Between the escape and the shaft choice the carrier drills down to the
## next section (#1959, `DigScene`): the escape screen's press starts the dig,
## with the depth of the level escaped and of the next one, and the panel
## stays hidden and takes no press until `DigMotion.done` says the dig has
## played its least time (`min_seconds` in `xr/dig_scene.json`). Nothing is
## loading while the dig plays: the confirm closes the panel and the dig and
## the next level is built a frame later, behind a dark frame
## (`LevelChange.CONFIRMED`, #1980). The panel
## then appears in front of the still-digging hangar, and the dig ends when
## the panel closes. On the presets in its `still_presets` the hangar holds
## still and only the rock moves; the camera is never moved (CMF-3, ARC-3).
## It reads the run's depth and writes nothing (MP-2).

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
## The carrier's dig before and behind the panel (#1959); under the rig once `attach` has run.
var dig: DigScene = null
## Read for the preset's number only; null counts as preset 1, the still one.
var comfort: ComfortWiring = null

var _actions: Dictionary = {}
## Set by `open`, so the dig starts on the first update.
var _dig_depths: Vector2i = Vector2i.ZERO
## True from `open` until the dig has played its least time: the panel is hidden
## and takes no press. Never set without a dig.
var _digging: bool = false
## Seconds the taken pick's name still shows; 0 while there is none.
var _naming_left: float = 0.0


## Hangs the panel under `rig`. Calling it again adds nothing.
func attach(rig: Node3D) -> void:
	if panel != null or rig == null:
		return
	panel = ShaftPanel.new(look, shapes)
	rig.add_child(panel)
	sounds = ShaftChoiceSounds.new()
	panel.add_child(sounds)
	dig = DigScene.new()
	rig.add_child(dig)  # Beside the panel, so it shows while the panel is still hidden.
	aiming.rig = rig


func is_open() -> bool:
	return model != null


## True once the panel is open and the dig before it has played its least
## time, so the shafts show and a press is taken.
func choosing() -> bool:
	return is_open() and not _digging and not naming()


## True while only the name of whoever picked still shows: the choice is made
## and its level is being built or flown (#2921).
func naming() -> bool:
	return _naming_left > 0.0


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
	_actions = {}
	_dig_depths = depths(run)
	_digging = dig != null
	if sounds != null and not _digging:
		sounds.opened()
	return true


## The depth of the level `run` just escaped and of the one the dig goes down
## to, as `Vector2i(from, to)`; 1 to 2 without a run. Called after the escape
## moved the run on, so its current level is already the next one.
static func depths(run: RunWiring) -> Vector2i:
	if run == null or run.state == null:
		return Vector2i(1, 2)
	var next: int = run.state.current_depth()
	return Vector2i(maxi(next - 1, 1), next)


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
	if _digging:
		_dig_first(paused, head_point, delta_seconds)
		if _digging:
			return false
		revealed = true  # The dig has played: the panel shows this frame and takes presses from the next.
	var before: int = model.highlight
	var kind: String = ""
	var taken: bool = false
	if not paused and not _actions.is_empty():  # No frame read since opening: nothing pressed yet.
		kind = model.update(_actions)
		if kind != "" and run != null:
			taken = RunLevelEnd.suspend(run) if kind == RunSuspend.ROW_KIND else run.choose(kind)
	if not taken and run != null and run.chosen_elsewhere():
		taken = true  # Another co-op player's pick was taken (#2391, #2700): this panel closes as on a confirm.
	if not taken and panel != null:
		panel.transform = head_point
		if not paused:
			_point()
	if not revealed:
		_show_dig(0.0 if paused else delta_seconds)
	if sounds != null:
		if not taken and run != null and run.holds(kind):  # Sent to the host (#2700): a select, not a refusal.
			sounds.hear(before, model.highlight, "", false, delta_seconds)
			sounds.play(ShaftSoundTable.SELECT)
		else:
			sounds.hear(before, model.highlight, kind, taken, delta_seconds)
	var team: CoopRun = run as CoopRun
	if taken:
		if team == null or not _name_the_pick(team, head_point, xr_running):
			close()
		return true
	if team != null:
		model.put_note(team.requested, look["picks"]["waiting_text"])
	if panel != null:
		panel.show_model(model, xr_running)
		panel.play(0.0 if paused else delta_seconds, preset_number())
	return false


## Marks the shaft `team` took and says who picked it. False, showing nothing,
## when that is not known or the look gives it no time.
func _name_the_pick(team: CoopRun, head_point: Transform3D, xr_running: bool) -> bool:
	var picks: Dictionary = look["picks"]
	if team.chosen_by < 0 or not model.kinds.has(team.chose) or float(picks["taken_seconds"]) <= 0.0:
		return false
	model.highlight = model.kinds.find(team.chose)
	model.put_note(team.chose, ShaftPanelPicks.taken_text(picks, team.chosen_by, team.own_ship))
	model.settled = true
	_naming_left = float(picks["taken_seconds"])
	if dig != null:
		dig.finish()  # It moves, so it would freeze in view while the level is built (#1980).
	_keep_naming(head_point, xr_running, 0.0)
	return true


## One frame of the panel that only says who picked; closes it once its time is up.
func _keep_naming(head_point: Transform3D, xr_running: bool, seconds: float) -> void:
	_naming_left -= seconds
	if _naming_left <= 0.0:
		close()
	elif panel != null:
		panel.transform = head_point
		panel.show_model(model, xr_running)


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
## every press is dropped. Once the dig has played its least time `_digging`
## clears; the panel takes the next frame's controls, and a button held
## through the dig is not taken as a confirm.
func _dig_first(paused: bool, head_point: Transform3D, delta_seconds: float) -> void:
	_show_dig(0.0 if paused else delta_seconds, head_point)
	_actions = {}
	if panel != null:
		panel.show_model(null, false)
	if dig.motion.done(false):  # The level is built after the dig has closed, behind the dark (#1980).
		_digging = false
		if sounds != null:
			sounds.opened()


## Starts the dig on the first update after `open`, at the head point, then moves it on.
func _show_dig(seconds: float, head_point: Transform3D = Transform3D.IDENTITY) -> void:
	if dig == null:
		return
	if _dig_depths != Vector2i.ZERO:
		dig.start(preset_number(), head_point, _dig_depths.x, _dig_depths.y, model.place if model != null else Vector3i.ZERO)
		_dig_depths = Vector2i.ZERO
	else:
		dig.advance(seconds)
	dig.show_frame()


func close() -> void:
	model = null
	_actions = {}
	_dig_depths = Vector2i.ZERO
	_digging = false
	_naming_left = 0.0
	if dig != null:
		dig.finish()
	if panel != null:
		panel.show_model(null, false)
