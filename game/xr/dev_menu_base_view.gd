class_name DevMenuBaseView
extends RefCounted

## How the dev menu reads at the home base, as seen from the seat (#1548,
## CRW-2): whether its plate overlaps a station screen, how tall its row text
## looks, and how far its corners are from straight ahead. Shared by the unit
## tests and the `menu_plate` acceptance check, so both hold the menu to one
## formula. Measures only; it changes nothing (ARC-3, CMF-8).


## The four corners of `screen`'s face in `space`'s coordinates.
static func screen_corners(screen: HubStationScreen, space: Node) -> Array[Vector3]:
	var at: Transform3D = HubScreenMeasure.in_space_of(screen, space)
	var half: Vector2 = screen.face_size() * 0.5
	var found: Array[Vector3] = []
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		found.append(at * Vector3(corner.x * half.x, corner.y * half.y, 0.0))
	return found


## Why `menu`'s plate overlaps one of `stations`' screens seen from `eye` (in
## `space`'s coordinates), as the screens stand now; "" when it overlaps none.
static func overlap(menu: DevMenu, stations: HubStations, space: Node, eye: Vector3) -> String:
	var plate: Transform3D = HubScreenMeasure.in_space_of(menu.plate(), space)
	for id: String in stations.ids:
		var screen: HubStationScreen = stations.screen(id)
		if screen != null and DevMenuCover.overlaps(eye, plate, screen_corners(screen, space)):
			return "the plate overlaps %s's screen" % id
	return ""


## The smallest capital height of `menu`'s shown row labels, in degrees from
## `seat` (a pose in `space`'s coordinates); 180 with no row shown.
static func smallest_text_deg(menu: DevMenu, space: Node, seat: Transform3D, cap_ratio: float) -> float:
	var smallest: float = 180.0
	for child: Node in menu.get_children():
		var label: Label3D = child as Label3D
		if label == null or not label.visible or not label.name.begins_with(DevMenu.ENTRY_PREFIX):
			continue
		var at: Transform3D = HubScreenMeasure.in_space_of(label, space)
		var cap: float = HubScreenMeasure.cap_height_m(label.font_size, label.pixel_size, cap_ratio,
			at.basis.get_scale().y)
		smallest = minf(smallest, HubScreenMeasure.angle_deg(cap, at.origin.distance_to(seat.origin)))
	return smallest


## The largest angle between `seat`'s straight ahead and a corner of `menu`'s plate, in degrees.
static func widest_corner_deg(menu: DevMenu, space: Node, seat: Transform3D) -> float:
	var plate: Transform3D = HubScreenMeasure.in_space_of(menu.plate(), space)
	var ahead: Vector3 = -seat.basis.z.normalized()
	var widest: float = 0.0
	for corner: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
		var to: Vector3 = plate * Vector3(corner.x, corner.y, 0.0) - seat.origin
		widest = maxf(widest, rad_to_deg(ahead.angle_to(to)))
	return widest


## Why `menu` at the base does not read from `seat`: row text under `min_deg`
## tall, or a plate corner beyond its base place's `max_view_deg`; "" when it reads.
static func problem(menu: DevMenu, space: Node, seat: Transform3D, min_deg: float, cap_ratio: float) -> String:
	var text: float = smallest_text_deg(menu, space, seat, cap_ratio)
	if text < min_deg:
		return "row text is %.2f° tall from the seat, under %.2f°" % [text, min_deg]
	var corner: float = widest_corner_deg(menu, space, seat)
	if corner > menu.base_place.max_view_deg:
		return "a plate corner is %.1f° from straight ahead, beyond %.1f°" % [corner, menu.base_place.max_view_deg]
	return ""
