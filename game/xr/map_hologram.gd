class_name MapHologram
extends MapHologramHold

## The explored mine as a small hologram held in the hand (MAP-1, #314): the
## `MapWireframe` outline of the explored boxes as one emissive line mesh in a
## cube of `size_m`. A click of `show_map` opens and closes it (#914); a hold of
## the shared label button toggles the labels (#335). It holds no session, so it
## never writes simulation state or comfort settings (ARC-3, CMF-6, MP-2).
## Ship dart, exit, reactor, route, fires and miners are `MapOverlays` (#1120);
## `set_zoom` scales all about the hand (#549); the look is `MapLook` data (ARC-4).
## Holding it in the hand, mounting it in the cockpit (`mount_on`, #1321) and turning
## it against the ship are `MapHologramHold`, which this extends (#2077).
## Its effects (#614) are `MapSweep`, `MapDrawIn` and `MapShimmer` (`advance_effects`).

const NODE_NAME: String = "MapHologram"
const LINES_NAME: String = "Lines"
const MARKER_NAME: String = MapOverlays.MARKER_NAME
const EXIT_NAME: String = MapOverlays.EXIT_NAME
const REACTOR_NAME: String = MapOverlays.REACTOR_NAME
const DEFAULT_LOOK_FILE: String = "res://xr/map_look.json"
## Seconds the shared `show_map` button is held for a hold (labels), not a click (map, #914).
const HOLD_SECONDS: float = 0.4
## Look used when the file is missing or rejected.
const FALLBACK_LOOK: Dictionary = MapLook.FALLBACK

## Set when the last look file was rejected; empty otherwise.
var look_error: String = ""

var _look: Dictionary = FALLBACK_LOOK
## Level space -> hologram space, as `MapWireframe.fit_to_cube` fits the lines.
var _fit: Transform3D = Transform3D.IDENTITY
var _lines: MeshInstance3D = MeshInstance3D.new()
var _overlays: MapOverlays = MapOverlays.new()
var _zoom: float = MapZoom.START
var _toggle: MapToggle = MapToggle.new()
var _sweep: MapSweep = MapSweep.new()
var _draw_in: MapDrawIn = MapDrawIn.new()
var _shimmer: MapShimmer = MapShimmer.new()


func _init() -> void:
	name = NODE_NAME
	visible = false
	_lines.name = LINES_NAME
	_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lines)
	_overlays.add_to(self)
	load_look()


## Applies the look file at `path` via `MapLook.load_file`; a missing or rejected
## file leaves the built-in look and sets `look_error`, which it returns. Colours and
## sizes apply on the next `build`; the zoom re-clamps and all re-places now (#561).
func load_look(path: String = DEFAULT_LOOK_FILE) -> String:
	var loaded: Dictionary = MapLook.load_file(path)
	_look = loaded["look"]
	look_error = loaded["error"]
	set_zoom(_zoom)
	return look_error


## The look the next `build` uses.
func look() -> Dictionary:
	return _look


## Redraws the map from the boxes of `union` listed in `explored`, and the
## boxes in `revealed` (a Surveyor's reveal, #1393) dimmer, fitted together.
func build(union: BoxUnion, explored: Array[int], revealed: Array[int] = []) -> void:
	var outlines: Dictionary = MapWireframe.outlines(union, explored)
	var points: PackedVector3Array = MapWireframe.joined(outlines, explored)
	var dim: PackedVector3Array = MapWireframe.segments(union, revealed) if not revealed.is_empty() \
		else PackedVector3Array()
	_overlays.set_explored(union, explored)
	_draw_in.note(union, explored, revealed, points, dim, outlines)
	_fit = fit_transform(points + dim, float(_look["size_m"]))
	_lines.mesh = _draw_in.mesh(float(_look["size_m"]), _look, _fit)
	_overlays.rebuild_meshes(_look)
	_overlays.place_markers(_view())
	_place_route()


## Explored line segments drawn by the last `build`.
func segment_count() -> int:
	return MapShapes.segments_in(_lines.mesh as ArrayMesh, MapShapes.EXPLORED_SURFACE)


## Number of revealed, dimmer line segments drawn by the last `build` (#1393).
func revealed_segment_count() -> int:
	return MapShapes.segments_in(_lines.mesh as ArrayMesh, MapShapes.REVEALED_SURFACE)


## Moves the marker to the ship's level-space `position` (a copy), fitted like the lines.
func set_ship_position(position: Vector3) -> void:
	_draw_in.ship_at = position
	_overlays.set_ship_position(position, _view())


func marker_position() -> Vector3:
	return _overlays.marker.position


## Turns the marker to the ship's `orientation` (a copy); the fit only scales, so it carries over.
func set_ship_orientation(orientation: Basis) -> void:
	_overlays.set_ship_orientation(orientation)
	_ship_turn = orientation.orthonormalized()
	_apply_basis()


## Marks the exit (the entrance, RUN-3) and the reactor at level-space copies of
## their positions, fitted like the lines; the reactor shows only while `reactor_known`,
## in the look's dead colour once `reactor_destroyed` (#913).
func set_markers(exit_at: Vector3, reactor_at: Vector3, reactor_known: bool, reactor_destroyed: bool = false) -> void:
	_overlays.set_markers(exit_at, reactor_at, reactor_known, reactor_destroyed, _look, _view())


## The exit and reactor markers' nodes, for reading their meshes and materials.
func marker_nodes() -> Array[MeshInstance3D]:
	return [_overlays.exit, _overlays.reactor]


func exit_marker_position() -> Vector3:
	return _overlays.exit.position


func reactor_marker_position() -> Vector3:
	return _overlays.reactor.position


## Draws the suggested route through `points_m` and a cross at each of `blocked_m`
## (level-space copies, as `KnownRoute` gives them), fitted like the lines.
func show_route(points_m: PackedVector3Array, blocked_m: PackedVector3Array) -> void:
	_overlays.set_route(points_m, blocked_m)
	_place_route()


## Removes the route and the blocked markers.
func clear_route() -> void:
	show_route(PackedVector3Array(), PackedVector3Array())


func route() -> MapRoute:
	return _overlays.route


## Marks each burning fire entry at `centres_m` with radius `radii_m` (level-
## space copies), fitted like the lines; see `MapFires`. Empty arrays remove them.
func show_fires(centres_m: PackedVector3Array, radii_m: PackedFloat32Array) -> void:
	_overlays.set_fires(centres_m, radii_m)
	_place_route()


func fires() -> MapFires:
	return _overlays.fires


## Pins a trapped miner at each of `at_m` (level-space copies); none when empty (#1072).
func show_miners(at_m: PackedVector3Array) -> void:
	_overlays.set_miners(at_m)
	_place_route()


## Whether the exit marker is drawn: once `set_markers` was called.
func exit_marker_shown() -> bool:
	return _overlays.exit.visible


## Whether the reactor marker is drawn: once `set_markers` said it is known.
func reactor_marker_shown() -> bool:
	return _overlays.reactor.visible


## Closes the map on a restart, a level switch and a destroyed ship, so it never greets a new level open (#914).
func close() -> void:
	visible = false


## Runs the sweep (#1996), draw-in (#1997) and shimmer (#1998) by `delta` seconds, once a frame after the open state is set.
func advance_effects(delta: float) -> void:
	if _draw_in.advance(visible, delta):
		_lines.mesh = _draw_in.mesh(float(_look["size_m"]), _look, _fit)
	_shimmer.apply(_lines, visible, delta, _look)
	_sweep.apply(_lines, visible, delta, _look)


func sweep() -> MapSweep:
	return _sweep


func draw_in() -> MapDrawIn:
	return _draw_in


func shimmer() -> MapShimmer:
	return _shimmer


## One frame of `show_map` down or up, when no label toggle shares it; see `MapToggle.press`.
func press(pressed: bool) -> void:
	visible = _toggle.press(pressed, visible)


## Opens or closes the map from `show_map` in `buttons`; see `MapToggle.read`.
func read(mapping: ThumbstickMapping, buttons: Dictionary, shared: ClickHold = null) -> void:
	visible = _toggle.read(mapping, buttons, shared, visible)


## Scales the map by `factor`, clamped to the look's limits, about the hand anchor
## (its origin), so the held point stays put. Marker sizes keep their floors; `build` keeps it.
func set_zoom(factor: float) -> void:
	_zoom = clampf(factor, float(_look["min_zoom"]), float(_look["max_zoom"]))
	_lines.scale = Vector3.ONE * _zoom
	_overlays.place_ship(_view())
	_overlays.place_markers(_view())
	_place_route()


func zoom() -> float:
	return _zoom


## Level space -> hologram space; see `MapShapes.fit_transform`.
static func fit_transform(points: PackedVector3Array, edge_m: float) -> Transform3D:
	return MapShapes.fit_transform(points, edge_m)


func _look_size_m() -> float:
	return float(_look["size_m"])


func _place_route() -> void:
	_overlays.place_route(_view(), _look)


func _view() -> Transform3D:
	return MapZoom.scaled(_fit, _zoom)

