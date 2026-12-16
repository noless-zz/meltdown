class_name HubStationDraw
extends RefCounted

## Makes and draws the view on a home base station's screen (the Fitting
## Bay's ship, the Workbench's tree or Parts Locker, a board), from the hub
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
	HubFittingPicture.draw(views[id], drawing, screen.shown_rows(), first, face, look, icons)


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
