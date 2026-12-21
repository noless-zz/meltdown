class_name MeltdownWiring
extends RefCounted

## Joins the level's reactor and the run's outcome to what the main scene shows
## (RUN-2, RUN-5, LGT-1, #359): the reactor view in the level, the meltdown
## countdown and the outcome row on the status panel. It also draws the
## level's meltdown debris (RUN-4), spheres, box slabs (#479) and fire (#499)
## alike, and holds the reactor's and the fire's flicker still while the session
## is paused (CMF-8, PLT-7, #422).
##
## `burning_fires` picks the fire entries that burn now out of the same debris
## copy, for the hologram map (#520, MAP-2). `MapRouteWiring` hands them to the
## map with the route, because that is where the map is reached during the
## meltdown and `main.gd` must not grow.
##
## `escape` adds the escape cues (#617): the large countdown and the arrow to
## the exit in the cockpit, and the sign at the exit. It hangs here so that
## `main.gd` need not change; `attach` takes the map's route search for the
## arrow (#695). `flares` draws the burning flares (#1603) for the same reason.
##
## It also hands the level's walls the seconds since the reactor died, for
## their emergency look (`MeltdownWalls`, #1454, GFX-6). The seconds count
## simulation ticks, so a paused session holds the pulse still (CMF-8).
##
## It sits beside `main.gd`, like `CombatWiring` and `MapWiring`, because it
## reads the `net/` session, which `view/` and `xr/` may not depend on. The
## reactor reaches the view as a `SessionSnapshots.reactor` copy and the outcome
## through the read-only `Sim.outcome`, so nothing here writes simulation state
## (MP-2). The panel rows never move or animate (CMF-3).

## The reactor, under the world node while the session has one, null otherwise.
var reactor_view: ReactorView = null
## The debris, under the world node while the session has some, null otherwise.
var debris_view: DebrisView = null
## The countdown and arrow in the cockpit and the exit sign (#617).
var escape: EscapeCueWiring = EscapeCueWiring.new()
## The burning flares and their lights (#1603).
var flares: FlareWiring = FlareWiring.new()

## The node whose space is the simulation's; set by `attach`.
var _world: Node3D = null
## The view whose pipes were last fitted to the walls, and where (#1310).
var _fitted_view: ReactorView = null
var _fitted_at: Vector3 = Vector3.ZERO
## The tick the reactor was first seen dead, for the walls; -1 before.
var _walls_death_tick: int = -1


## Remembers `world`, the node whose space is the simulation's, and shows
## `session`'s reactor there at once, so no frame goes without it. A session
## without a reactor (the test tunnel) gets no view. `route`, the map's route
## search, is handed to the arrow once; a later attach without it keeps it.
func attach(world: Node3D, session: LocalSession, route: MapRouteWiring = null) -> void:
	_world = world
	if route != null:
		escape.route_wiring = route
	escape.attach(world, session)
	flares.attach(world)
	update(session, null)


## Once per frame, after the ticks: places the reactor view from a copy of the
## session's reactor, and hands `panel`, if given, the outcome (hidden while
## running). The countdown reaches the panel in `ShipGauges` (#1216).
func update(session: LocalSession, panel: StatusPanel) -> void:
	if session == null:
		return
	var reactor: ReactorState = SessionSnapshots.reactor(session.sim.reactor)
	_follow(reactor, session.sim.walls)
	if reactor_view != null:
		reactor_view.frozen = session.holds_still()
	_follow_debris(SessionSnapshots.debris(session.sim.debris), session.sim.tick)
	_show_walls(reactor, session.sim.tick)
	if panel != null:
		panel.show_outcome(session.sim.outcome())
	escape.update(session, panel)
	flares.update(session)


## Seconds of meltdown left on `reactor`, a session copy: its ticks at 60 a second.
static func seconds_left(reactor: ReactorState) -> float:
	return float(reactor.meltdown_ticks_left) / float(ReactorState.TICKS_PER_SECOND)


## The centres and radii of the fire entries in `snapshot`, a
## `SessionSnapshots.debris` copy, that burn at the tick it was taken: a fire
## kind, not held, and no time left until it catches. Returns
## `[PackedVector3Array, PackedFloat32Array]`, both empty when nothing burns.
static func burning_fires(snapshot: Dictionary) -> Array:
	var centres: PackedVector3Array = PackedVector3Array()
	var radii: PackedFloat32Array = PackedFloat32Array()
	var positions: Array[Vector3] = snapshot[SessionSnapshots.DEBRIS_POSITIONS]
	var kinds: Array[String] = snapshot[SessionSnapshots.DEBRIS_KINDS]
	var held: Array[bool] = snapshot[SessionSnapshots.DEBRIS_HELD]
	var seconds: Array[float] = snapshot[SessionSnapshots.DEBRIS_SECONDS]
	var sizes: Array[float] = snapshot[SessionSnapshots.DEBRIS_RADII]
	for index: int in positions.size():
		if kinds[index] == MeltdownFire.KIND_FIRE and not held[index] and seconds[index] == 0.0:
			centres.append(positions[index])
			radii.append(sizes[index])
	return [centres, radii]


## The hull `reactor`, a session copy, has left as a fraction of its start;
## a start of zero reads as none left.
static func hull_fraction(reactor: ReactorState) -> float:
	return reactor.hull / reactor.max_hull if reactor.max_hull > 0.0 else 0.0


## Creates, moves or removes the view so it matches `reactor`, a copy or null.
## A new view runs its pipes out to `walls`, read only (#1310).
func _follow(reactor: ReactorState, walls: BoxUnion) -> void:
	if reactor == null:
		if reactor_view != null:
			reactor_view.get_parent().remove_child(reactor_view)
			reactor_view.queue_free()
			reactor_view = null
		return
	if reactor_view == null:
		if _world == null:
			return
		reactor_view = ReactorView.new()
		_world.add_child(reactor_view)
	reactor_view.show_state(reactor.position(), reactor.radius(), hull_fraction(reactor),
		reactor.destroyed, seconds_left(reactor))
	# The walls are searched once per place, not every frame.
	if walls != null and (_fitted_view != reactor_view or _fitted_at != reactor.position()):
		reactor_view.fit_pipes(walls)
		_fitted_view = reactor_view
		_fitted_at = reactor.position()


## Hands the level view's walls the seconds since `reactor`, a copy or null,
## died, read at simulation tick `tick`; a live reactor or none turns the look
## off. The death tick starts over when the tick runs back (a new session).
func _show_walls(reactor: ReactorState, tick: int) -> void:
	var view: LevelView = _world.get_node_or_null(LevelView.NODE_NAME) as LevelView if _world != null else null
	if reactor == null or not reactor.destroyed:
		_walls_death_tick = -1
	elif _walls_death_tick < 0 or _walls_death_tick > tick:
		_walls_death_tick = tick
	if view != null:
		view.meltdown_walls.show(-1.0 if _walls_death_tick < 0
				else float(tick - _walls_death_tick) / float(ReactorState.TICKS_PER_SECOND))


## Creates, feeds or removes the debris view so it matches `snapshot`, a
## `SessionSnapshots.debris` copy taken at simulation tick `tick`. The fire
## flicker follows that tick, not frame time, so a paused session, whose tick
## stands still, keeps the same fire frame (CMF-8). A level without debris gets
## no view.
func _follow_debris(snapshot: Dictionary, tick: int) -> void:
	var positions: Array[Vector3] = snapshot[SessionSnapshots.DEBRIS_POSITIONS]
	if positions.is_empty():
		if debris_view != null:
			debris_view.get_parent().remove_child(debris_view)
			debris_view.queue_free()
			debris_view = null
		return
	if debris_view == null:
		if _world == null:
			return
		debris_view = DebrisView.new()
		_world.add_child(debris_view)
	debris_view.boxes = VisibleBoxes.of_world(_world)  # Hidden with its box (#1382).
	debris_view.show_debris(positions, snapshot[SessionSnapshots.DEBRIS_RADII],
		snapshot[SessionSnapshots.DEBRIS_SOLID], snapshot[SessionSnapshots.DEBRIS_HELD],
		snapshot[SessionSnapshots.DEBRIS_SECONDS], snapshot[SessionSnapshots.DEBRIS_SIZES],
		snapshot[SessionSnapshots.DEBRIS_KINDS], tick)
