class_name HubStationKeep
extends RefCounted

## Builds every station's pictures when the home base opens, under its
## arrival fade, so that opening, closing and stepping through a station
## afterwards makes nothing new (#1537, PRF-1, CRW-2, CMF-8).
##
## The drawings keep what they make (`HubKept`), so the pictures only have to
## be drawn once: the walk takes each station into use in turn and steps
## through every row, exactly as the stick would, drawing each. A row whose
## press only changes what the station shows (a Fitting Bay slot's item list,
## the Workbench's other face) is pressed and its rows are walked too, and
## the Workbench's pages are flipped through as its stick does (#1771). Rows
## that craft, fit, launch or resume are never pressed, so the walk changes no
## profile, fitting or simulation state (MP-2); it ends where the hub opens,
## choosing a station. It calls the hub text by method name, as `HubStations`
## does, and names no meta class.
##
## The walk is spread over frames (#1567, PRF-7): `begin` sets it up and each
## `walk` draws on, in the same order, until the frame's budget of drawing
## time (the look's `open_walk_ms`) is spent, at least one drawing a frame.
## `prepare` still walks it all at once, for tests and the panel-less paths.
##
## It also shows `HubWarm` for the look's `warm_seconds`, so the renderer and
## the font meet every kind of piece and letter under the fade.

## The hub text's actions whose press only changes what a station shows.
const VIEW_ACTIONS: Array[String] = ["slot", "face"]
## More rows than any station has; the walk stops at a station's last row.
const MAX_ROWS: int = 200

var warm: HubWarm
## Drawings the last walk made, and pieces it freed as no longer shown.
var drawn: int = 0
var forgotten: int = 0
## Drawing time a `walk` may take per frame, in microseconds (the look's `open_walk_ms`).
var budget_usec: int = 4000
## Frames the last walk took, counting the frame it ended on.
var frames: int = 0

var _seconds: float = 0.0
var _stations: HubStations = null
var _redraw: Callable
## Index into the stations' ids of the station being walked.
var _station: int = 0
## Whether the walk's current station was taken into use yet.
var _entered: bool = false
## The row of the station's own list being walked, from the top.
var _step: int = 0
## True while walking the rows behind a view-only press; `_inner_step` counts them.
var _inner: bool = false
var _inner_step: int = 0
## True while walking the station's pages, as its stick flips them (#1771).
var _paging: bool = false


## Hangs the warm pieces behind `screen`'s face.
func _init(screen: HubStationScreen, look: Dictionary, screen_look: Dictionary, icons: HubIcons, layers: int) -> void:
	var sizes: Array[int] = []
	for size: Variant in [screen_look["title_font_size"], screen_look["open_title_font_size"],
			screen_look["row_font_size"], icons.numbers["count_font_size"]]:
		if not sizes.has(int(size)):
			sizes.append(int(size))
	warm = HubWarm.new(screen_look, sizes, str(look["mark_text"]), layers)
	screen.add_child(warm)
	_seconds = float(screen_look.get("warm_seconds", HubScreenLook.FALLBACK["warm_seconds"]))
	budget_usec = roundi(1000.0 * float(screen_look.get("open_walk_ms", HubScreenLook.FALLBACK["open_walk_ms"])))


## With `stations` just opened on its hub text and choosing a station: draws
## every station's every row once with `redraw` (the stations' own), in one go.
func prepare(stations: HubStations, views: Array, redraw: Callable) -> void:
	begin(stations, views, redraw)
	while not walk(-1):
		pass


## Starts a walk of every station's every row with `redraw`, to be drawn by
## `walk`, and starts the warm pieces' time. `views` are the drawings made so
## far; what they kept and no longer show is freed first.
func begin(stations: HubStations, views: Array, redraw: Callable) -> void:
	forgotten = 0
	for view: Node3D in views:
		forgotten += int(view.call("forget_unseen"))
	drawn = 0
	frames = 0
	_stations = stations
	_redraw = redraw
	_station = 0
	_entered = false
	warm.start(_seconds)


## Whether a walk is under way.
func walking() -> bool:
	return _stations != null


## One frame of the walk: draws on until `budget` microseconds have passed
## (the look's by default; a negative budget walks to the end), at least one
## drawing. True once the walk is done, the hub choosing again.
func walk(budget: int = budget_usec) -> bool:
	if _stations == null:
		return true
	frames += 1
	var started: int = Time.get_ticks_usec()
	while _stations != null:
		_draw_next()
		if budget >= 0 and Time.get_ticks_usec() - started >= budget:
			break
	return _stations == null


## Ends a walk where it is, leaving the hub choosing a station (a close under way).
func stop() -> void:
	if _stations == null:
		return
	_stations.in_use = ""
	_stations.hub.call("leave_station")
	_stations = null


func advance(seconds: float) -> void:
	warm.advance(seconds)


## Draws the walk's next row and moves on to the one after it.
func _draw_next() -> void:
	var hub: Object = _stations.hub
	if not _entered:
		var id: String = _stations.ids[_station]
		_stations.in_use = id
		hub.call("choose_station", id)
		hub.call("move", -MAX_ROWS)
		_entered = true
		_step = 0
		_inner = false
		_paging = false
	_redraw.call()
	drawn += 1
	if _inner:
		_inner_step += 1
		if _moved_on(hub) and _inner_step < MAX_ROWS:
			return
		_inner = false
		hub.call("choose_station", _stations.in_use)  # Back out, onto the row it was on.
		hub.call("move", -MAX_ROWS)
		if _step != 0:  # `move(0)` would read every station's rows afresh (#1863).
			hub.call("move", _step)
	elif not _paging and VIEW_ACTIONS.has(str((hub.call("selected") as Dictionary).get("action", ""))):
		hub.call("press")
		hub.call("move", -MAX_ROWS)
		_inner = true
		_inner_step = 0
		return
	_step += 1
	if not _paging and _moved_on(hub) and _step < MAX_ROWS:
		return
	if _paged_on(hub):
		return
	_entered = false
	_station += 1
	if _station >= _stations.ids.size():
		stop()


## Moves the selection one row down; false when it was already on the last.
func _moved_on(hub: Object) -> bool:
	var line: int = hub.call("selected_line")
	hub.call("move", 1)
	return int(hub.call("selected_line")) != line


## After a station's rows, where its stick flips pages (the Workbench, #1771):
## onto its first page, then each next one, as the stick shows them, since a
## page holds the tree's window on a whole branch. False once the last page
## was drawn, or for a station without pages.
func _paged_on(hub: Object) -> bool:
	if not hub.has_method("page_shown"):
		return false
	if not _paging:
		hub.call("choose_station", _stations.in_use)  # Its first page, as the station opens.
		_paging = int(hub.call("page_shown")) >= 0
		return _paging
	var page: int = hub.call("page_shown")
	hub.call("flip", 1)
	return int(hub.call("page_shown")) != page
