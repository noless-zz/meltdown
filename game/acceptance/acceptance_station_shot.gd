class_name AcceptanceStationShot
extends RefCounted

## Photographs a home base station's screen with the item's card under it, for
## the checks behind the Workbench's and the Locker's
## pictures, and the dialog over the cradle ship's pins (`shoot_dialog`, #3089),
## for the Fitting Bay's (#2717, DEV-6, DEV-8, CRW-2). Gate G6 asks the owner to approve
## these pictures, so they have to show the words and the place the pilot sees.
##
## A step of a check that opened the base with `AcceptanceDrawnBase` calls
## `shoot`: from the pilot's eye at the station, looking at the middle of the
## screen and its add-on panel (`HubCardPanel`). The screen, its title and the
## card's words must not be one flat colour in it (`AcceptanceBoardShot`).

## The pictures' field of view: the screen in use and its panel, with a little room round them.
const FOV_DEG: float = 60.0


## Saves station `id`'s screen as `file` in the screenshots' `folder`, noted in
## `base.measured` as `what`'s. Returns the problem with it, or ""; a station
## with no card showing is a problem unless `with_card` is false.
static func shoot(base: AcceptanceDrawnBase, folder: String, file: String, id: String, what: String,
		with_card: bool = true) -> String:
	var screen: HubStationScreen = base.hub.stations.screen(id)
	var card: HubItemCardView = card_on(screen) if with_card else null
	if with_card and card == null:
		return "no item's card shows under %s's screen" % id
	var room: HubRoom = base.hub.room
	var seen: String = base.note_shot(what, AcceptanceBoardShot.take(base.runner, room,
		base.runner.screenshots.dir.path_join(folder).path_join(file), room.pilot_eye.origin, screen, screen.face_size(),
		screen.get_node("Title") as Label3D, FOV_DEG, card, aim(screen.face_size(), HubStationTemplate.load_file())))
	return "" if seen == "" else "in the picture of the %s, %s" % [what, seen]


## Saves the dialog on the cradle ship (#3089), as `shoot` does a screen: from the
## pilot's eye, looking a little under it, where its pin and what fits it are.
## Its plate and its words must not be one flat colour.
static func shoot_dialog(base: AcceptanceDrawnBase, folder: String, file: String, what: String) -> String:
	var dialog: HubFitDialog = base.hub.stations.dialog()
	if dialog == null or not dialog.visible:
		return "no dialog shows on the ship"
	var room: HubRoom = base.hub.room
	var seen: String = base.note_shot(what, AcceptanceBoardShot.take(base.runner, room,
		base.runner.screenshots.dir.path_join(folder).path_join(file), room.pilot_eye.origin, dialog.lay, dialog.lay.size_m, null,
		FOV_DEG, dialog.lay, Vector2(0.0, -dialog.lay.size_m.y)))
	return "" if seen == "" else "in the picture of the %s, %s" % [what, seen]


## The card that shows on `screen`, or null.
static func card_on(screen: Node3D) -> HubItemCardView:
	for found: Node in screen.find_children("*", "Node3D", true, false):
		if found is HubItemCardView and HubScreenMeasure.shown_under(found as Node3D, screen):
			return found as HubItemCardView
	return null


## The middle of a screen of `face_m` metres and `template`'s panel under it, on the face.
static func aim(face_m: Vector2, template: Dictionary) -> Vector2:
	return Rect2(-face_m * 0.5, face_m).merge(HubStationTemplate.panel_rect(template)).get_center()
