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
## profile, fitting or simulation state (MP-2); it ends choosing a station. It
## calls the hub text by method name, as `HubStations` does: no meta class.
##
## The walk is spread over frames (#1567, PRF-7): `begin` sets it up and each
## `walk` draws on, in the same order, within the frame's budget of drawing
## time (the look's `open_walk_ms`), at least one step a frame.
## `prepare` still walks it all at once, for tests and the panel-less paths.
##
## Before a station is taken into use, the hub text reads ahead what choosing
## it asks for, a piece at a time (`read_ahead`, #2236). The Workbench's rows,
## layout and pages, read in one go as it was chosen, on top of the drawing
## before it, made the opening's longest frame (44 to 46 ms on the headset).
##
## Every step is one of a few kinds, each timed as it is walked
## (`HubWalkCosts`, #2440): a piece read ahead, taking a station into use, its
## first drawing, and a later row. A step is only started when what a step of
## its kind is expected to cost still fits in what is left of the frame's
## budget. A drawing not yet timed only starts a frame; reading and taking a
## station into use are light, and before one is timed it is expected to cost
## nothing (before #2440 a dear step could start after a cheap one). The
## Workbench's view and first page's nodes are made in a step of their own
## before its first drawing (#2470); no other station gets one. A station's
## later rows are drawn with the stations' row drawing, which at the Workbench
## leaves out the room's shared pictures and the other stations (#2463).
##
## It also shows `HubWarm` for the look's `warm_seconds`: the renderer and
## the font meet every kind of piece and letter under the fade.

## The hub text's actions whose press only changes what a station shows.
const VIEW_ACTIONS: Array[String] = ["slot", "face"]
## More rows than any station has; the walk stops at a station's last row.
const MAX_ROWS: int = 200
## The kinds of step (`HubWalkCosts`).
const READ: String = "read"
const ENTER: String = "enter"
const FIRST: String = "first"
const ROW: String = "row"
const MAKE: String = "make"
## Kinds expected to cost nothing before they are timed.
const LIGHT: Array[String] = [READ, ENTER]

var warm: HubWarm
## Drawings the last walk made, and pieces it freed as no longer shown.
var drawn: int = 0
var forgotten: int = 0
## Drawing time a `walk` may take per frame, in microseconds (the look's `open_walk_ms`).
var budget_usec: int = 4000
## Frames the last walk took, counting the frame it ended on.
var frames: int = 0
## Microseconds now; a test sets a fake clock.
var clock: Callable = Callable(Time, "get_ticks_usec")
## What each kind of step has cost at most, this walk.
var costs: HubWalkCosts = HubWalkCosts.new()

var _seconds: float = 0.0
var _stations: HubStations = null
var _redraw: Callable
var _redraw_row: Callable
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
## Whether what choosing the walk's next station asks for was read ahead (#2236).
var _read: bool = false
## Whether the station in use is still to be drawn the first time.
var _first: bool = false
## Whether the station in use still has its view made ahead of its first drawing.
var _make: bool = false
var _icons: HubIcons
var _screen_look: Dictionary


## Hangs the warm pieces behind `screen`'s face.
func _init(screen: HubStationScreen, look: Dictionary, screen_look: Dictionary, icons: HubIcons, layers: int) -> void:
	var sizes: Array[int] = []
	for size: Variant in [screen_look["title_font_size"], screen_look["open_title_font_size"],
			screen_look["row_font_size"], icons.numbers["count_font_size"]]:
		if not sizes.has(int(size)):
			sizes.append(int(size))
	_icons = icons
	_screen_look = screen_look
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


## Starts a walk of every station's every row with `redraw` (its later rows
## with `redraw_row`, when given), to be drawn by `walk`, and starts the warm
## pieces' time. `views`' kept pieces no longer shown are freed first.
func begin(stations: HubStations, views: Array, redraw: Callable, redraw_row: Callable = Callable()) -> void:
	forgotten = 0
	for view: Node3D in views:
		forgotten += int(view.call("forget_unseen"))
	drawn = 0
	frames = 0
	_stations = stations
	_redraw = redraw
	_redraw_row = redraw_row if redraw_row.is_valid() else redraw
	_station = 0
	_entered = false
	_read = false
	_first = false
	_make = false
	costs.clear()
	warm.start(_seconds)


## Whether a walk is under way.
func walking() -> bool:
	return _stations != null


## One frame of the walk: steps on while the next step is expected to fit in
## what is left of `budget` microseconds (the look's by default; a negative
## budget walks to the end), at least one step. A step that alone costs more
## than the budget passes it: on the desktop only a station's first drawing,
## which #2441 cuts. True once the walk is done, the hub choosing again.
func walk(budget: int = budget_usec) -> bool:
	if _stations == null:
		return true
	frames += 1
	var started: int = clock.call()
	var first: bool = true
	while _stations != null:
		var kind: String = _next_kind()
		if not first and budget >= 0 and not _fits(kind, budget - (int(clock.call()) - started)):
			break
		var before: int = clock.call()
		_take_step()
		costs.note(kind, int(clock.call()) - before)
		first = false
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


## The kind of the walk's next step. A drawing's kind names its station: a
## Workbench row costs about twice a Crew row. Reading ahead and taking a
## station into use are short beside a drawing at every station.
func _next_kind() -> String:
	if not _read and not _entered:
		return READ
	if not _entered:
		return ENTER
	if _make:
		return MAKE + "/" + _stations.ids[_station]
	return (FIRST if _first else ROW) + "/" + _stations.ids[_station]


## Whether a step of `kind` is expected to fit in `left` microseconds.
func _fits(kind: String, left: int) -> bool:
	if costs.expected(kind) < 0:
		return LIGHT.has(kind) and left >= 0
	return costs.fits(kind, left)


## Walks one step of the kind `_next_kind` names.
func _take_step() -> void:
	if not _read and not _entered:
		_read = not _read_piece()
	elif not _entered:
		_enter()
	elif _make:
		_make_view()
	else:
		_draw_next()


## Takes the walk's station into use, on its top row; its drawing is the next step.
func _enter() -> void:
	var id: String = _stations.ids[_station]
	_stations.in_use = id
	_stations.hub.call("choose_station", id)
	_stations.hub.call("move", -MAX_ROWS)
	_entered = true
	_first = true
	_make = _makes_view(_stations.hub, id)
	_step = 0
	_inner = false
	_paging = false


## Draws the walk's next row and moves on to the one after it.
func _draw_next() -> void:
	var hub: Object = _stations.hub
	(_redraw if _first else _redraw_row).call()
	_first = false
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
	_read = false
	_station += 1
	if _station >= _stations.ids.size():
		stop()


## Reads ahead one piece of what taking the walk's next station into use asks
## of the hub text. True while pieces are left to read.
func _read_piece() -> bool:
	var hub: Object = _stations.hub
	return hub.has_method("read_ahead") and bool(hub.call("read_ahead", _stations.ids[_station]))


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


## Whether station `id`, just taken into use, shows a tree or locker face with no view yet.
func _makes_view(hub: Object, id: String) -> bool:
	if _stations._views.has(id) or not hub.has_method("shows_tree"):
		return false
	return bool(hub.call("shows_tree")) or bool(hub.call("shows_locker"))


## Makes the Workbench's view and the nodes its first drawing places, hidden until it shows them.
func _make_view() -> void:
	var id: String = _stations.ids[_station]
	var kind: String = "tree" if bool(_stations.hub.call("shows_tree")) else "locker"
	var view: HubTreeView = HubStationDraw.make(_stations._views, _stations.screen(id), id, kind, _icons, _screen_look)
	view.visible = false
	view.make_ahead(_stations.hub.call("drawing"))
	_make = false
