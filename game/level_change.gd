class_name LevelChange
extends RefCounted

## The change from one level to the next in the main scene (#2029, RUN-1,
## RUN-3, CMF-8): which restart a frame asks for, the fade over it, and the
## restart itself. Split out of `main.gd` so the level change after the shaft
## choice (#1980) can grow here without growing `main.gd`.
##
## A restart is asked for by the hub's launch (the run has already moved on,
## #1093) or by an end screen's press, which a shaft confirm answers in a run
## with shafts (#990). `main.gd`'s `restart_level` keeps its name for the dev
## menu, the abandon row and the checks; it calls `restart` here.
##
## Static, with what it needs passed in on each call, because tests swap
## `main.gd`'s wirings (`meltdown`) after the scene is ready. It builds a new
## session through `LevelStart`'s loading path and never writes simulation
## state itself (MP-2).
##
## A shaft confirm does not build on its own frame (#1980). The headset's
## compositor keeps the last frame sent while `_process` runs, so a level
## built on the confirm frame left the dig and the panel frozen in view for
## the whole build. The confirm frame instead hides both and holds the fade
## fully dark (`CONFIRMED`); `main.gd` builds the level on the next frame,
## behind that dark frame, and the end screen's fade-in starts on the frame
## after the build, exactly as it did after a build on the confirm frame.
## A co-op team's panel is the exception (#2921): it stays up over that dark
## and the build, standing still, to say who picked, and the fade-in starts when
## it closes.

## No restart this frame.
const NONE: int = 0
## An end screen's press, or a shaft confirm: the ended session decides the next level.
const RESTART: int = 1
## The hub's launch: the run already moved on from the ended session.
const LAUNCH: int = 2
## A shaft confirm: the panel and the dig are hidden and the view is dark this
## frame; the level is built on the next (#1980). Never built on this frame.
const CONFIRMED: int = 3


## The restart this frame asks for, after the frame's ticks. The hub goes
## first; the end screens wait behind it, and an end screen that opens the
## hub (`HubWiring.open_after`) asks for none. A press that closes the shaft
## panel asks for `CONFIRMED`, built a frame later; a suspend from the panel
## opens the hub at once, as before.
static func due(hub: HubWiring, destroyed: DestroyedWiring, level_start: LevelStart, session: LocalSession,
		recentre: HeadRecentre, delta_seconds: float, xr_running: bool) -> int:
	var flight: CoopFlight = level_start.coop_flown
	destroyed.escape.in_coop = flight != null  # A co-op level's escape is the co-op run's (#2391).
	destroyed.escape.coop_run = flight.coop_run if flight != null else null
	destroyed.escape.team = flight.escape_ready if flight != null else null
	destroyed.escape.choice.team_row.flight = flight
	if flight != null:
		CoopEscapeTogether.follow(flight, Time.get_ticks_msec())
		CoopNextLevel.follow(flight)
		CoopRunStats.follow(level_start)
		CoopRunKeep.follow(flight)
	if flight != null and not hub.is_open() and flight.ended_early(Time.get_ticks_msec()):
		destroyed.reset()
		if hub.open_after(level_start, session):  # Back to the base with the reason (MP-8).
			return NONE
	if hub.update(session.paused, RigViews.head_point(recentre), delta_seconds):
		destroyed.reset()  # Their fade is done: the hub's own fades the mine in (#1396).
		return LAUNCH
	var choosing: bool = destroyed.escape.choice.is_open()
	if not hub.is_open() and destroyed.update(session, delta_seconds, recentre, xr_running) \
			and not hub.open_after(level_start, session):
		return CONFIRMED if choosing else RESTART
	return NONE


## The restart this frame flies, given whether the last frame held a
## confirm's build (`held`) and, if not, what `due` asked. A held build is
## built now without asking `due`: the ended session's end screens stay as
## the confirm left them, panel closed and fade dark. `CONFIRMED` flies
## nothing yet.
static func to_build(held: bool, asked: int) -> int:
	if held:
		return RESTART
	return NONE if asked == CONFIRMED else asked


## The fade over the eyes: the darkest of the reset hold's, the end screens',
## the menu's and the hub's; fully dark while a confirm's build waits for
## the next frame (`holding`, #1980), whatever the others say.
static func fade_alpha(reset_hold: ResetHold, destroyed: DestroyedWiring, dev_menu: DevMenuWiring,
		hub: HubWiring, holding: bool = false) -> float:
	if holding:
		return 1.0
	return maxf(maxf(reset_hold.alpha, destroyed.fade_alpha()), maxf(dev_menu.alpha, hub.alpha()))


## The session that flies the level, or a run's next one, from its start
## (#616), in place of `ended`. `moved_on` when the run already moved on
## from `ended` (the hub's launch). A focus pause carries over; the menu
## holds its own (#1245).
static func restart(world: Node3D, level_start: LevelStart, input: ShipInputSource, ended: LocalSession,
		meltdown: MeltdownWiring, recentre: HeadRecentre, moved_on: bool) -> LocalSession:
	var paused: bool = ended.paused_by(LocalSession.PAUSE_FOCUS)
	var session: LocalSession = level_start.fresh_session(world, input, null if moved_on else ended)  # A run moves on first (#989).
	session.paused = paused
	meltdown.attach(world, session)
	recentre.request()
	return session
