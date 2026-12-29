class_name DestroyedWiring
extends RefCounted

## Joins the session's local ship to what the pilot sees and feels when it is
## lost (#616, RUN-7, CMB-2, PLT-6): the fade and `SHIP DESTROYED` screen with
## the restart prompt, and the low-hull and shield-break pulses before that.
##
## It sits beside `main.gd`, like `CombatWiring`, because it reads the `net/`
## session, which `xr/` may not depend on. It reads copies of the ship only;
## a restart is answered to `main.gd`, which loads the level again (MP-2).
##
## It also runs the escape's end screen (`EscapeEndWiring`, #751) on the same
## restart button, so `main.gd` restarts after either end without growing.
##
## In a run the screen lists what earlier escapes kept and what this level
## lost, from copies (#1376, RUN-7, MP-2). When the press ends the run and
## opens the base (`HubOpening.ends_run`), both end screens' prompts say so.
## In a co-op level both read the team's run, not the solo run that waits at the
## base (#2999, `EscapeEndWiring.flown`, `coop_ends_run`), and tell what was kept before the
## level as `EscapeEndWiring.kept_told` says (#3237).
##
## In co-op a lost pilot stays with the team while the level goes on (#2998,
## COOP-4, `PodWait`): the screen says that the escape pod waits for a tow, or,
## without one, that the team flies on, in place of the restart prompt. The view
## fades back in once a teammate tows the pod to the repair point (#2392). When
## the team escapes, the escape's end screen takes over in the same dark.
##
## In co-op the screens start, and count, from the game every headset agrees on
## (#3025, `PodWait.agreed`), so a loss the host takes back darkens nothing. The
## pulses and the tone follow the ship flown ahead, as a hit is felt at once.
##
## A pilot who is out may watch the others fly from a control room (#3198,
## `CoopWatchWiring`). Its dark is one with the end screens', and while it is up
## their words step back.
##
## The low-hull tone (#1456) runs here on the same copy of the hull as the
## pulses, silenced once the ship is out of the mine (#3200) and whenever an end
## screen or the shaft choice is up; `main.gd`
## does not call `update` while the base is open, so it never sounds there.

## The A button: the restart press in right-handed mode. Left-handed, the
## pointing hand's twin, X, restarts (`restart_button`, #1496).
const RESTART_BUTTON: String = "right_button_lower"
## The flat build's restart key, read here so `main.gd` stays short, and the
## button name that counts as it, so tests can press it without a keyboard.
const KEYBOARD_KEY: Key = KEY_ENTER
const KEYBOARD_BUTTON: String = "restart_key"

var sequence: DestroyedSequence = DestroyedSequence.load_file()
var haptics: DefenceHaptics = DefenceHaptics.load_shipped()
var hull_warning: HullWarning = HullWarning.new()
## Under the rig origin once `attach` has run, null before.
var screen: DestroyedScreen = null
var escape: EscapeEndWiring = EscapeEndWiring.new()
## Hides the status panel and the map while an end screen is up (#1228).
var cover: EndScreenCover = EndScreenCover.new()
## Draws the controllers over the dark fade while an end screen is up (#1468).
var hands: HandsOverFade = HandsOverFade.new()
## The control room a pilot who is out watches the others from (#3198).
var watch: CoopWatchWiring = CoopWatchWiring.new()
## Whether the fade went down on some frame while an end screen was up, since
## the last `reset`; the acceptance check reads it (#1228, CMF-8).
var fade_dropped: bool = false
## The launch's level and run, read to tell whether the press ends the run; null in tests without one.
var level_start: LevelStart = null
## The lists the screen was last told to show; read where there is no screen node.
var lists_shown: String = ""

## Says which hand confirms (#1496); its rig is set by `attach`.
var aiming: AimHand = AimHand.new()

var _last_alpha: float = 0.0

var _restart_held: bool = false


## Hangs the screen under `rig` and hands the warnings the controllers.
## `p_level_start` tells whether a press ends the run (#1376). Calling it again adds nothing.
func attach(rig: Node3D, left: XRController3D, right: XRController3D, p_level_start: LevelStart = null) -> void:
	if p_level_start != null:
		level_start = p_level_start
		escape.choice.comfort = p_level_start.comfort  # The dig scene's still preset (#1959).
	haptics.left_controller = left
	haptics.right_controller = right
	hull_warning.attach(rig)
	escape.attach(rig)
	if rig != null:
		aiming.rig = rig
		cover.attach(rig)
		hands.attach(rig)
	if screen != null or rig == null:
		return
	screen = DestroyedScreen.new(escape.lists)
	rig.add_child(screen)


## The button that restarts now: A, or X in left-handed mode.
func restart_button() -> String:
	return AimHand.confirm_button(aiming.hand())


## Reads this frame's buttons: the restart button, the same hand's pulled
## trigger (`AimHand.confirm_held`, #1538), or Enter in the flat build, restarts.
func read_buttons(buttons: Dictionary) -> void:
	_restart_held = AimHand.confirm_held({"buttons": buttons}, aiming.hand()) or bool(buttons.get(KEYBOARD_BUTTON, false)) \
		or Input.is_physical_key_pressed(KEYBOARD_KEY)


## Once per frame after the ticks. Runs the warnings and the sequence from a
## copy of the local ship, holding the sequence still while the session is
## paused, and puts the screen at the head point; then the escape's end
## screen. Returns true on the frame the level should restart.
func update(session: LocalSession, delta_seconds: float, recentre: HeadRecentre,
		xr_running: bool) -> bool:
	var ship: ShipState = session.current_ship()
	var shield: float = ship.shield / ship.max_shield if ship.max_shield > 0.0 else 0.0
	var hull: float = ship.hull / ship.max_hull if ship.max_hull > 0.0 else 0.0
	haptics.update(shield, hull, xr_running)
	var agreed_hull: float = PodWait.agreed_hull(session)
	var team_escaped: bool = agreed_hull <= 0.0 and PodWait.escaped(session)
	if team_escaped and sequence.line_shown():
		escape.sequence.take_over(sequence)
	var due: bool = sequence.update(1.0 if team_escaped else agreed_hull,
		0.0 if session.holds_still() else delta_seconds, _restart_held, PodWait.team_flies(session))
	if due:
		haptics.reset()
	hull_warning.update(hull, 0.0 if session.holds_still() else delta_seconds,
		end_screen_up() or hull <= 0.0 or ship.escaped or session.sim.outcome() != ExitRule.Outcome.RUNNING,
		RigViews.head_point(recentre))
	escape.to_base = ends_run(session)
	lists_shown = lost_lists(session) if sequence.line_shown() else ""
	if screen != null:
		var rows: Array[Dictionary] = []
		if lists_shown != "":
			rows = lost_rows(session)
		screen.transform = RigViews.head_point(recentre)
		screen.show_state(sequence.line_shown(), sequence.prompt_shown(), xr_running, lists_shown,
			escape.lists.base_prompt(xr_running, aiming.hand()) if escape.to_base else "", rows,
			sequence.wait_shown(), sequence.fade_alpha(), DestroyedScreen.WAIT_TEXT \
				if PodWait.waiting(PodWait.agreed(session), session.own_ship) else DestroyedScreen.TEAM_TEXT)
	var escape_due: bool = escape.update(session, delta_seconds, _restart_held, RigViews.head_point(recentre),
		xr_running)
	_watch_fade()
	return due or escape_due


## True when the restart press after `session` ends the run and opens the base.
func ends_run(session: LocalSession) -> bool:
	if escape.in_coop:
		return escape.coop_ends_run(session)
	return level_start != null and HubOpening.ends_run(level_start, session)


## What earlier escapes kept and this level lost, from copies of the flown
## run's banked counts (the team's in co-op) and `session`'s; "" outside a run.
func lost_lists(session: LocalSession) -> String:
	if _team_flies_on(session):
		return escape.lists.waiting_text(escape.coop_run.state.banked.duplicate(),
			PodWait.agreed(session).collected.duplicate(), escape.kept_told())
	var run: RunWiring = escape.flown()
	if run == null or run.state == null:
		return ""
	var sim: Sim = PodWait.agreed(session)
	return escape.lists.destroyed_text(run.state.banked.duplicate(), sim.collected.duplicate(),
		RunLevelEnd.rescued_in(sim), escape.kept_told())


## `lost_lists` as the screen's icon rows (#1810); empty outside a run.
func lost_rows(session: LocalSession) -> Array[Dictionary]:
	if _team_flies_on(session):
		return escape.lists.waiting_rows(escape.coop_run.state.banked.duplicate(),
			PodWait.agreed(session).collected.duplicate(), escape.kept_told())
	var run: RunWiring = escape.flown()
	if run == null or run.state == null:
		return []
	var sim: Sim = PodWait.agreed(session)
	return escape.lists.destroyed_rows(run.state.banked.duplicate(), sim.collected.duplicate(),
		RunLevelEnd.rescued_in(sim), escape.kept_told())


## Whether a teammate can still bring out what the level gave (#3078).
func _team_flies_on(session: LocalSession) -> bool:
	return escape.in_coop and escape.coop_run != null and escape.coop_run.state != null and PodWait.team_flies(session)


## True from the frame either end screen starts its fade until the press that
## ends it, and while the shaft panel holds the view dark after an escape.
func end_screen_up() -> bool:
	return sequence.line_shown() or escape.sequence.line_shown() or escape.choice.is_open()


## Hides both end screens' words this frame; called after `update`, which shows them again.
func stand_back() -> void:
	if screen != null:
		screen.visible = false
	if escape.screen != null:
		escape.screen.visible = false


## Hides the panel and map and raises the hands while an end screen or the
## control room is up, and notes a fade that went down.
func _watch_fade() -> void:
	var up: bool = end_screen_up()
	var covered: bool = up or watch.fade.dark >= 1.0
	cover.update(covered)
	hands.update(covered)
	var alpha: float = fade_alpha()
	if up and alpha < _last_alpha:
		fade_dropped = true
	_last_alpha = alpha if up else 0.0


## The fade's opacity this frame from either end screen or the control room, 0..1.
func fade_alpha() -> float:
	return maxf(screens_alpha(), watch.fade.dark)


## The end screens' part of it.
func screens_alpha() -> float:
	return maxf(sequence.fade_alpha(), escape.fade_alpha())


## Back to flying with neither end screen up and no fade (#917): what a
## restart leaves once its fade-in is over, reached at once. The acceptance
## runner calls it before each step, because a step swaps the session without
## the restart press that would otherwise take a screen down.
func reset() -> void:
	sequence = DestroyedSequence.new({"fade_seconds": sequence.fade_seconds, "hold_seconds": sequence.hold_seconds})
	haptics.reset()  # As on the restart frame, so the next low hull warns again.
	hull_warning.reset()
	if screen != null:
		screen.visible = false
	escape.reset()
	watch.drop()
	lists_shown = ""
	cover.restore()
	hands.update(false)
	fade_dropped = false
	_last_alpha = 0.0
