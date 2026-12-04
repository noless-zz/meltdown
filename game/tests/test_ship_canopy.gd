extends RefCounted

## The ship's canopy per cockpit style (#1770, GFX-2, CRW-2, ARC-4, ARC-3):
## every cockpit file has a canopy in the ship look whose window outline,
## distance, window count and frame agree with it (the cockpit files are only
## read here); the drawn glass has that size; the cradle ship wears the canopy
## of the cockpit flown; and from the seat the whole ship is in view.

const COCKPITS: String = "res://xr/cockpits"
const LAYER: int = 1 << 19


func test_every_cockpit_file_has_a_canopy_that_matches_it() -> String:
	var look: ShipLook = ShipLook.load_file()
	if look.error != "":
		return "the shipped look is refused: %s" % look.error
	var styles: Dictionary = look.look[ShipLook.CANOPIES]["styles"]
	var files: PackedStringArray = _cockpit_files()
	if files.size() != styles.size():
		return "%d cockpit files but %d canopy styles %s" % [files.size(), styles.size(), styles.keys()]
	for file: String in files:
		var style: String = HubRoomShip.style_of(file)
		var cockpit: CockpitSpec = CockpitSpec.load_file(file)
		if cockpit.error != "":
			return "%s is refused: %s" % [file, cockpit.error]
		if not styles.has(style):
			return "the ship look has no canopy for the %s cockpit" % style
		var canopy: Dictionary = styles[style]
		var window: Vector2 = Vector2(cockpit.window_half_angle_h_deg, cockpit.window_half_angle_v_deg)
		if not (canopy["window_deg"] as Vector2).is_equal_approx(window):
			return "%s: canopy window %s, cockpit window %s" % [style, canopy["window_deg"], window]
		if not is_equal_approx(canopy["distance_m"], cockpit.frame_distance_m):
			return "%s: canopy %.2f m from the eye, cockpit frame %.2f m" % [style, canopy["distance_m"], cockpit.frame_distance_m]
		# A cockpit file has one window: the frame's shapes all lie outside it.
		if int(canopy["windows"]) != 1:
			return "%s: %d canopy windows, the cockpit has one" % [style, canopy["windows"]]
		if not is_equal_approx(canopy["frame_deg"], cockpit.pillar_width_deg):
			return "%s: canopy frame %.1f degrees, cockpit pillars %.1f" % [style, canopy["frame_deg"], cockpit.pillar_width_deg]
	return ""


func test_the_drawn_glass_has_the_cockpit_window_size() -> String:
	var look: ShipLook = ShipLook.load_file()
	var eye: Vector3 = look.look[ShipLook.CANOPIES]["eye_m"]
	var model: ShipModel = ShipModel.create(look)
	var problem: String = ""
	for file: String in _cockpit_files():
		var style: String = HubRoomShip.style_of(file)
		var cockpit: CockpitSpec = CockpitSpec.load_file(file)
		model.use_canopy(style)
		var glass: MeshInstance3D = model.canopy_pieces()[0]
		var half: Vector3 = glass.transform.basis.get_scale()
		var distance: float = cockpit.frame_distance_m
		var across: float = distance * sin(deg_to_rad(cockpit.window_half_angle_h_deg))
		var up: float = distance * sin(deg_to_rad(cockpit.window_half_angle_v_deg))
		var front: float = eye.z - (glass.position.z - half.z)
		var outline_deg: float = rad_to_deg(atan2(half.x, eye.z - glass.position.z))
		if problem == "" and glass.material_override != look.material("canopy"):
			problem = "%s: the first canopy piece is not the glass" % style
		if problem == "" and not (is_equal_approx(half.x, across) and is_equal_approx(half.y, up)):
			problem = "%s: glass %.3f across and %.3f up, the cockpit window %.3f and %.3f" % [style, half.x, half.y, across, up]
		if problem == "" and not is_equal_approx(front, distance):
			problem = "%s: glass front %.3f m ahead of the eye, the cockpit frame %.3f m" % [style, front, distance]
		if problem == "" and absf(outline_deg - cockpit.window_half_angle_h_deg) > 0.5:
			problem = "%s: window edge %.1f degrees from ahead, the cockpit %.1f" % [style, outline_deg, cockpit.window_half_angle_h_deg]
		var frame: MeshInstance3D = model.canopy_pieces()[1]
		var standing: bool = absf(frame.transform.basis.y.normalized().z) > 0.9  # Its ring's axis points ahead.
		if problem == "" and standing != (cockpit.pillar_width_deg > 0.0):
			problem = "%s: an arch is %s for %.1f degree pillars" % [style, standing, cockpit.pillar_width_deg]
		if problem == "" and model.pieces().size() > ShipLook.MAX_PIECES:
			problem = "%s: %d pieces, over %d" % [style, model.pieces().size(), ShipLook.MAX_PIECES]
	model.free()
	return problem


func test_the_cradle_ship_wears_the_canopy_of_the_cockpit_flown() -> String:
	var data: Dictionary = HubRoomSpec.load_shipped().ship
	var model: ShipModel = HubRoomShip.build(data, LAYER)
	var problem: String = ""
	if model.canopy_style() != "open":
		problem = "with no cockpit named the canopy is %s, not the default open" % model.canopy_style()
	HubRoomShip.follow(model, "res://xr/cockpits/anchored.json", LAYER)
	if problem == "" and model.canopy_style() != "anchored":
		problem = "the anchored cockpit gives the %s canopy" % model.canopy_style()
	for piece: MeshInstance3D in model.pieces():
		if problem == "" and piece.layers != LAYER:
			problem = "a rebuilt piece left the room's layer"
	if problem == "" and not model.transform.is_equal_approx(HubRoomShip.pose(data)):
		problem = "the rebuild moved the ship off its cradle"
	HubRoomShip.follow(model, "user://custom_cockpit.json", LAYER)
	if problem == "" and model.canopy_style() != "open":
		problem = "an unknown cockpit gives %s, not the default" % model.canopy_style()
	if problem == "" and model.use_canopy("open"):
		problem = "asking for the canopy already drawn rebuilt the ship"
	model.free()
	return problem


func test_the_whole_ship_is_in_view_from_the_seat() -> String:
	var data: Dictionary = HubRoomSpec.load_shipped().ship
	var problem: String = ""
	for file: String in _cockpit_files():
		var model: ShipModel = HubRoomShip.build(data, LAYER, HubRoomShip.style_of(file))
		var angle: float = HubRoomShip.view_angle_deg(model)
		if problem == "" and angle > HubRoomShip.VIEW_HALF_ANGLE_DEG:
			problem = "%s: part of the ship is %.1f degrees from ahead, past %.0f" % [file, angle, HubRoomShip.VIEW_HALF_ANGLE_DEG]
		model.free()
	var aside: Dictionary = data.duplicate()
	aside["position"] = Vector3(2.5, -0.33, -1.0)
	var off: ShipModel = HubRoomShip.build(aside, LAYER)
	if problem == "" and HubRoomShip.view_angle_deg(off) <= HubRoomShip.VIEW_HALF_ANGLE_DEG:
		problem = "a ship beside the seat counts as in view"
	off.free()
	return problem


func test_bad_canopy_fields_are_named() -> String:
	var shipped: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ShipLook.PATH))
	var cases: Dictionary = {
		"\"canopies.default\"": func(raw: Dictionary) -> void: raw["canopies"]["default"] = "bubble",
		"\"canopies.glass\"": func(raw: Dictionary) -> void: raw["canopies"]["glass"] = "gold",
		"\"canopies.styles.open.window_deg\"": func(raw: Dictionary) -> void: raw["canopies"]["styles"]["open"]["window_deg"] = [5, 30],
		"\"canopies.styles.open.windows\" must be a whole": func(raw: Dictionary) -> void: raw["canopies"]["styles"]["open"]["windows"] = 1.5,
		"more than": func(raw: Dictionary) -> void: raw["canopies"]["styles"]["guided"]["windows"] = 4,
		"unknown key \"tint\"": func(raw: Dictionary) -> void: raw["canopies"]["styles"]["glass"]["tint"] = 1,
	}
	for wanted: String in cases:
		var raw: Dictionary = shipped.duplicate(true)
		(cases[wanted] as Callable).call(raw)
		var look: ShipLook = ShipLook.new()
		look.use(raw)
		if wanted not in look.error:
			return "wanted an error naming %s, got \"%s\"" % [wanted, look.error]
	var plain: ShipLook = ShipLook.new()
	plain.use(ShipLook.PLAIN)
	if not plain.canopy_pieces("open").is_empty() or plain.canopy_style("open") != "":
		return "a look without canopies draws one"
	return ""


func test_a_two_pane_canopy_draws_a_bar_between_the_panes() -> String:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ShipLook.PATH))
	raw["canopies"]["styles"]["open"]["windows"] = 2
	var look: ShipLook = ShipLook.new()
	look.use(raw)
	if look.error != "":
		return "refused: %s" % look.error
	var pieces: Array[Dictionary] = look.canopy_pieces("open")
	if pieces.size() != 3 or pieces[2]["shape"] != "box":
		return "a two-pane canopy drew %d pieces" % pieces.size()
	var glass_x: float = (pieces[0]["offset"] as Vector3).x
	return "" if is_equal_approx((pieces[2]["offset"] as Vector3).x, glass_x) else "the bar is not between the panes"


static func _cockpit_files() -> PackedStringArray:
	var files: PackedStringArray = []
	for name: String in DirAccess.get_files_at(COCKPITS):
		if name.get_extension() == "json":
			files.append(COCKPITS.path_join(name))
	files.sort()
	return files


func test_the_rig_views_dress_the_room_under_the_rig() -> String:
	var rig: Node3D = Node3D.new()
	var room: HubRoom = HubRoom.new()
	rig.add_child(room)
	HubRoomShip.follow_in(rig, "res://xr/cockpits/guided.json")
	var got: String = room.ship().canopy_style()
	HubRoomShip.follow_in(null, "res://xr/cockpits/glass.json")
	var bare: Node3D = Node3D.new()
	HubRoomShip.follow_in(bare, "res://xr/cockpits/glass.json")
	bare.free()
	rig.free()
	if got != "guided":
		return "the room under the rig wears the %s canopy, not guided" % got
	var text: String = FileAccess.get_file_as_string("res://rig_views.gd")
	return "" if text.contains("HubRoomShip.follow_in(") else "the rig's views never hand the room the cockpit file"
