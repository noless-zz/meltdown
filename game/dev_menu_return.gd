class_name DevMenuReturn
extends DevMenuEntry

## The menu's "Return to base" row (#1246, RUN-1, CRW-2, CMF-8): shown only
## while a run's level flies (`RunAbandon.flying_run`) or a co-op level does
## (`RunAbandon.coop_to_leave`, #3001). The confirm step lives
## in `DevMenuModel`: the first press arms the row, which then reads
## `confirm_return_text`, and only a second press returns `RETURN`. Choosing it
## closes the menu and fades the view out on the steady clock, as the Restart
## entry does; on the black frame `RunAbandon.abandon` ends the run as a lost
## ship and opens the hub, which keeps the view dark until its launch.
##
## In co-op the armed row says what the press does: a joiner leaves the team, a
## host ends the game for everyone. It also shows on the lost screen, where a
## pilot waits while the team flies on and has no other way home, and while the
## team chooses a shaft (#3110). There the view is dark behind the panel already, so
## the press leaves on its own frame, as a shaft confirm does: during a fade another
## pilot's pick could fly the team on and undo the press.

const FADE_SECONDS: float = DevMenuRestart.FADE_SECONDS
const LOG_PREFIX: String = DevMenuRestart.LOG_PREFIX

## The fade's opacity, 0 (clear) to 1 (black), for the fade quad.
var alpha: float = 0.0
## Set by `wire`; any of them null in tests without a scene.
var level_start: LevelStart = null
var hub: HubWiring = null
var destroyed: DestroyedWiring = null
var restart: Callable = Callable()

var _pending: bool = false
## The co-op level the pending return leaves; null when it abandons a solo run.
var _flight: CoopFlight = null
## When the fade began on the steady clock; < 0 before its first frame.
var _fade_from: float = -1.0


func _init() -> void:
	super([DevMenuSpec.KIND_RETURN], [DevMenuModel.RETURN], true)


## Called by `DevMenuWiring.attach` with what it was given. The hub is the
## object of `hub_open`, which is `HubWiring.is_open` in the game, so `main.gd`
## hands nothing new; another callable (tests) leaves no hub.
func wire(p_level_start: LevelStart, p_restart: Callable, p_destroyed: DestroyedWiring,
		hub_open: Callable) -> void:
	level_start = p_level_start
	restart = p_restart
	destroyed = p_destroyed
	hub = hub_open.get_object() as HubWiring if hub_open.is_valid() else null


## Before the menu opens: the row shows only while a run's or a co-op level flies,
## or a co-op team chooses a shaft. The solo shaft choice has its own Suspend row.
func show_on(model: DevMenuModel) -> void:
	var flight: CoopFlight = RunAbandon.coop_to_leave(level_start)
	if flight != null:
		model.set_run(true, model.spec.confirm_end_game_text if flight.is_host() else model.spec.confirm_leave_team_text)
		return
	model.set_run(model.place == DevMenuPlaces.MINE and RunAbandon.flying_run(level_start))


func choose(_result: String) -> void:
	_flight = RunAbandon.coop_to_leave(level_start)
	if _flight == null and not RunAbandon.flying_run(level_start):
		return
	print("%s %s" % [LOG_PREFIX, "abandons the run" if _flight == null else "leaves the co-op game"])
	if RunAbandon.choosing_shaft(_flight):
		RunAbandon.leave_coop(level_start, _flight)
		_flight = null
		return
	_pending = true
	_fade_from = -1.0  # Started on the next `advance`, on its clock.


## Whether a return waits for the view to go black.
func pending() -> bool:
	return _pending


## Once a frame: fades out and abandons, or leaves, on the black frame. The hub then
## holds the view dark, so this fade ends at once.
func advance(now: float) -> void:
	if not _pending:
		alpha = 0.0
		return
	if _fade_from < 0.0:
		_fade_from = now
	alpha = clampf((now - _fade_from) / FADE_SECONDS, 0.0, 1.0)
	if alpha < 1.0:
		return
	_pending = false
	_fade_from = -1.0
	var leaving: CoopFlight = _flight
	_flight = null
	if leaving != null:  # Never the solo run, even if the co-op level ended during the fade.
		if not RunAbandon.leave_coop(level_start, leaving):
			print("%s: the co-op level had already ended" % LOG_PREFIX)
	elif not RunAbandon.abandon(level_start, hub, destroyed, restart):
		print("%s: no run to abandon any more" % LOG_PREFIX)
	alpha = 0.0
