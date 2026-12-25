class_name HubStationDraw
extends RefCounted

## Makes and draws the view on a home base station's screen (the Fitting
## Bay's bars, the Workbench's tree or Parts Locker, a board), from the hub
## text's `drawing()`. Split from `HubStations` to keep that file short
## (#1771); it draws and reads nothing else (MP-2, ARC-3).


## Draws `drawing` (the hub text's) on station `id`'s `screen` on a face of
## `face` metres, or hides what was drawn; `views` holds each station's view
## by id. A station draws one kind of thing, so its view is made once.
static func draw(views: Dictionary[String, Node3D], screen: HubStationScreen, id: String, first: int,
		drawing: Dictionary, face: Vector2, template: Dictionary, icons: HubIcons, look: Dictionary) -> void:
	if drawing.is_empty():
		if views.has(id):
			views[id].visible = false
		return
	make(views, screen, id, str(drawing.get("kind", "")), icons, look)
	HubStationList.place(views[id], drawing, template, icons, look, HubRoom.LAYER_BIT)
	var view: Node3D = views[id]
	if view is HubBoardView:
		HubCrewPicture.draw(view as HubBoardView, drawing, screen.shown_rows(), first, face, look, icons)
	else:
		view.call("show_drawing", drawing, screen.shown_rows(), first, face)


## Draws station `id`, not in use, as its board at rest when its screen stays
## open and hub text `hub` has one (#3065); false, drawing nothing, otherwise.
static func at_rest(views: Dictionary[String, Node3D], screen: HubStationScreen, id: String, title: String,
		highlighted: bool, hub: Object, template: Dictionary, icons: HubIcons, look: Dictionary) -> bool:
	var drawing: Dictionary = hub.call("rest_drawing", id) if screen.stays_open and hub.has_method("rest_drawing") else {}
	if drawing.is_empty():
		return false
	screen.text_floor_m = float(drawing.get("text_floor_m", -INF))
	var face: Vector2 = HubStationList.lay_rows(screen, drawing, template)
	screen.show_at_rest(title, highlighted)
	if str(drawing.get("opening", "")) != "":
		screen.show_heading(drawing["opening"])
	draw(views, screen, id, 0, drawing, face, template, icons, look)
	return true


## The rows the station's screen writes with `drawing`: none while a card says
## the selected one, as the Fitting Bay's does ("quiet_rows", #3039) and the
## crew's figures' (`HubCrewPicture`, #1557); else `rows` as they are.
static func rows_for(drawing: Dictionary, rows: Array[String]) -> Array[String]:
	var none: Array[String] = []
	return none if bool(drawing.get("quiet_rows", false)) or HubCrewPicture.fills(drawing) else rows


## Makes station `id`'s view for drawings of `kind` on `screen`, unless
## `views` holds it already; returns it. The opening walk makes the Workbench's
## view as a step of its own (`HubStationKeep`, #2470), so the station's
## first drawing only draws.
static func make(views: Dictionary[String, Node3D], screen: HubStationScreen, id: String, kind: String,
		icons: HubIcons, look: Dictionary) -> Node3D:
	if not views.has(id):
		var kinds: Dictionary = {"tree": HubTreeView, "locker": HubTreeView, "board": HubBoardView}
		var made: GDScript = kinds.get(kind, HubFittingView)
		views[id] = made.new(icons, look, HubRoom.LAYER_BIT)
		screen.add_child(views[id])
	return views[id]
