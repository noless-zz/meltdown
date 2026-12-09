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

## No restart this frame.
const NONE: int = 0
## An end screen's press, or a shaft confirm: the ended session decides the next level.
const RESTART: int = 1
## The hub's launch: the run already moved on from the ended session.
const LAUNCH: int = 2


## The restart this frame asks for, after the frame's ticks. The hub goes
## first; the end screens wait behind it, and an end screen that opens the
## hub (`HubWiring.open_after`) asks for none.
static func due(hub: HubWiring, destroyed: DestroyedWiring, level_start: LevelStart, session: LocalSession,
		recentre: HeadRecentre, delta_seconds: float, xr_running: bool) -> int:
	if hub.update(session.paused, RigViews.head_point(recentre), delta_seconds):
		destroyed.reset()  # Their fade is done: the hub's own fades the mine in (#1396).
		return LAUNCH
	if not hub.is_open() and destroyed.update(session, delta_seconds, recentre, xr_running) \
			and not hub.open_after(level_start, session):
		return RESTART
	return NONE


## The fade over the eyes: the darkest of the reset hold's, the end screens',
## the menu's and the hub's.
static func fade_alpha(reset_hold: ResetHold, destroyed: DestroyedWiring, dev_menu: DevMenuWiring,
		hub: HubWiring) -> float:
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
