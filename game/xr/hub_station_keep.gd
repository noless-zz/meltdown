class_name HubStationKeep
extends RefCounted

## Builds every station's pictures when the home base opens, under its
## arrival fade, so that opening, closing and stepping through a station
## afterwards makes nothing new (#1537, PRF-1, CRW-2, CMF-8).
##
## The drawings keep what they make (`HubKept`), so the pictures only have to
## be drawn once: `prepare` takes each station into use in turn and steps
## through every row, exactly as the stick would, drawing each. A row whose
## press only changes what the station shows (a Fitting Bay slot's item list,
## the Workbench's other face) is pressed and its rows are walked too. Rows
## that craft, fit, launch or resume are never pressed, so the walk changes no
## profile, fitting or simulation state (MP-2); it ends where the hub opens,
## choosing a station. It calls the hub text by method name, as `HubStations`
## does, and names no meta class.
##
## It also shows `HubWarm` for the look's `warm_seconds`, so the renderer and
## the font meet every kind of piece and letter under the fade.

## The hub text's actions whose press only changes what a station shows.
const VIEW_ACTIONS: Array[String] = ["slot", "face"]
## More rows than any station has; the walk stops at a station's last row.
const MAX_ROWS: int = 200

var warm: HubWarm
## Drawings the last `prepare` made, and pieces it freed as no longer shown.
var drawn: int = 0
var forgotten: int = 0

var _seconds: float = 0.0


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


## With `stations` just opened on its hub text and choosing a station: draws
## every station's every row once with `redraw` (the stations' own), and starts
## the warm pieces' time. `views` are the drawings made so far; what they kept
## and no longer show is freed first.
func prepare(stations: HubStations, views: Array, redraw: Callable) -> void:
	forgotten = 0
	for view: Node3D in views:
		forgotten += int(view.call("forget_unseen"))
	drawn = 0
	var hub: Object = stations.hub
	for id: String in stations.ids:
		stations.in_use = id
		hub.call("choose_station", id)
		_walk(stations, hub, redraw, true)
	stations.in_use = ""
	hub.call("leave_station")
	warm.start(_seconds)


func advance(seconds: float) -> void:
	warm.advance(seconds)


## Draws each row of the station in use from the top down; with `deeper`,
## also the rows behind each press that only changes the view.
func _walk(stations: HubStations, hub: Object, redraw: Callable, deeper: bool) -> void:
	hub.call("move", -MAX_ROWS)
	for step: int in MAX_ROWS:
		redraw.call()
		drawn += 1
		if deeper and VIEW_ACTIONS.has(str((hub.call("selected") as Dictionary).get("action", ""))):
			hub.call("press")
			_walk(stations, hub, redraw, false)
			hub.call("choose_station", stations.in_use)  # Back out, onto the row it was on.
			hub.call("move", -MAX_ROWS)
			hub.call("move", step)
		var line: int = hub.call("selected_line")
		hub.call("move", 1)
		if int(hub.call("selected_line")) == line:
			return
