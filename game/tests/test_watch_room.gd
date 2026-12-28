extends RefCounted

## The control room a pilot who is out watches a teammate from (#3197, MP-1,
## CMF-3, CMF-8, GFX-6, ARC-4): closed all round, still and dark, a large screen
## ahead with the picture it is handed and never an old one, what the panel under
## it says, the fade, what covers what, and its data file. A picture of it is a
## matter for the eye: see the devlog of #3197.

## What the smallest line on the end screens, the prompt, fills of the view per
## font pixel: `DestroyedScreen.PROMPT_FONT` at `PIXEL_SIZE`, 1.5 m off.
const END_SCREEN_TEXT: float = DestroyedScreen.PROMPT_FONT * DestroyedScreen.PIXEL_SIZE / 1.5


static func _state(number: int, left: int, seconds: float = WatchRoomState.NO_MELTDOWN,
		view: String = "behind") -> WatchRoomState:
	var state: WatchRoomState = WatchRoomState.new()
	state.pilot_number = number
	state.ships_left = left
	state.seconds_left = seconds
	state.view = view
	return state


static func _texture() -> Texture2D:
	return ImageTexture.create_from_image(Image.create_empty(16, 9, false, Image.FORMAT_RGB8))


static func _box(room: WatchRoom, start: String) -> MeshInstance3D:
	for box: MeshInstance3D in room.parts.boxes:
		if box.name.begins_with(start):
			return box
	return null


## Where `label`'s words begin and end from side to side, from the eye point.
static func _span(label: Label3D) -> Vector2:
	var width: float = ThemeDB.fallback_font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		label.font_size).x * label.pixel_size
	var from: float = label.position.x
	if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		from -= width * 0.5
	elif label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		from -= width
	return Vector2(from, from + width)


func test_the_shipped_file_matches_the_fallback() -> String:
	var look: Dictionary = WatchRoomLook.parse(FileAccess.get_file_as_string(WatchRoomLook.DEFAULT_FILE))
	if look.has("error"):
		return "the shipped file was rejected: %s" % look["error"]
	return "" if look == WatchRoomLook.FALLBACK else "the shipped file and the fallback differ"


func test_a_bad_file_is_rejected_naming_the_field() -> String:
	var shipped: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(WatchRoomLook.DEFAULT_FILE))
	var bad: Array[Array] = [
		["wall_color", [0.1, 0.1, 1.5]], ["pixel_size", true], ["font_size", 4], ["no_picture_text", " "],
		["ships_many_text", "ships in the mine"], ["bar_size_m", [0.5, 0.0]], ["desk_size_m", [1.0, 1.0]],
		["screen_center_m", [0.0, 0.2, -1.9]], ["screen_center_m", [0.0, 0.2, -3.5]],
		["screen_size_m", [2.4, 1.35]], ["screen_size_m", [2.72, 4.0]], ["panel_center_m", [0.0, -1.5, -2.55]],
	]
	for case: Array in bad:
		var data: Dictionary = shipped.duplicate()
		data[case[0]] = case[1]
		var named: String = str(case[0]).replace("center_m", "").replace("size_m", "")
		var error: String = str(WatchRoomLook.parse(JSON.stringify(data)).get("error", ""))
		if not error.contains("\"%s" % named):
			return "%s as %s was not rejected by name: '%s'" % [case[0], case[1], error]
	var more: Dictionary = shipped.duplicate()
	more["sky"] = 1
	var fewer: Dictionary = shipped.duplicate()
	fewer.erase("view_seat_text")
	if not str(WatchRoomLook.parse(JSON.stringify(more)).get("error", "")).contains("sky"):
		return "an unknown key was accepted"
	return "" if str(WatchRoomLook.parse(JSON.stringify(fewer)).get("error", "")).contains("view_seat_text") \
		else "a missing key was accepted"


## A line from the eye in any direction meets a wall's inner face, also from a
## head that leans half a metre.
func test_the_room_is_closed_all_round() -> String:
	var room: WatchRoom = WatchRoom.new()
	var walls: Array[AABB] = []
	for box: MeshInstance3D in room.parts.boxes:
		for kind: String in ["Floor", "Roof", "Back", "Side"]:
			if box.name.begins_with(kind):
				walls.append(box.transform * box.get_aabb())
	var problem: String = "" if walls.size() == 6 else "the room has %d walls" % walls.size()
	for eye: Vector3 in [Vector3.ZERO, Vector3(0.5, 0.3, -0.5), Vector3(-0.5, -0.5, 0.5)]:
		for yaw: int in range(0, 360, 3):
			for pitch: int in range(-90, 91, 3):
				var ray: Vector3 = Vector3.FORWARD.rotated(Vector3.RIGHT, deg_to_rad(pitch)).rotated(Vector3.UP,
					deg_to_rad(yaw))
				if problem == "" and not walls.any(func(wall: AABB) -> bool: return wall.intersects_ray(eye, ray) != null):
					problem = "from %s the mine shows at yaw %d, pitch %d" % [eye, yaw, pitch]
	room.free()
	return problem


func test_the_screen_is_large_far_enough_and_shows_the_picture_upright() -> String:
	var room: WatchRoom = WatchRoom.new()
	var texture: Texture2D = _texture()
	room.show_room(texture, _state(2, 1), 1.0)
	var screen: MeshInstance3D = room.screen()
	var size: Vector2 = (screen.mesh as QuadMesh).size
	var material: StandardMaterial3D = screen.material_override as StandardMaterial3D
	var problem: String = ""
	if -screen.position.z < 2.0 or absf(screen.position.x) > 0.001:
		problem = "the screen stands at %s" % screen.position
	elif rad_to_deg(2.0 * atan(size.x * 0.5 / -screen.position.z)) < 50.0:
		problem = "the screen fills under 50 degrees"
	elif material.albedo_texture != texture or room.picture() != texture:
		problem = "the screen does not show the picture"
	elif material.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED or material.albedo_color != Color.WHITE:
		problem = "the picture is lit or tinted: %s" % material.albedo_color
	elif screen.basis != Basis.IDENTITY or material.uv1_scale != Vector3.ONE or material.uv1_offset != Vector3.ZERO:
		problem = "the picture is turned or mirrored"
	elif room.no_picture_shown():
		problem = "\"No picture\" stands over the picture"
	room.free()
	return problem


## Neither white nor the last game's frame: no picture is dark and says so, and
## a room that went away has let go of its picture.
func test_without_a_picture_the_screen_is_dark_and_says_so() -> String:
	var room: WatchRoom = WatchRoom.new()
	var texture: Texture2D = _texture()
	var problem: String = ""
	for after: String in ["built", "lost", "away"]:
		if after == "lost":
			room.show_room(texture, _state(2, 1), 1.0)
		elif after == "away":
			room.show_room(texture, _state(2, 1), 1.0)
			room.show_room(texture, _state(2, 1), 0.0)
			if room.visible or room.picture() != null:
				problem = "at fade 0 the room is shown or keeps the picture"
		room.show_room(null, _state(2, 1), 1.0)
		var color: Color = (room.screen().material_override as StandardMaterial3D).albedo_color
		if problem == "" and (room.picture() != null or not room.no_picture_shown()):
			problem = "%s: the screen keeps a picture or does not say there is none" % after
		elif problem == "" and color.get_luminance() > 0.1:
			problem = "%s: the empty screen is %s" % [after, color]
	room.free()
	return problem


func test_the_panel_says_who_how_and_what_is_left() -> String:
	var room: WatchRoom = WatchRoom.new()
	var panel: WatchRoomPanel = room.panel
	var state: WatchRoomState = _state(3, 2, 83.9, "ahead")
	state.hull = 0.25
	state.shield = 0.5
	room.show_room(null, state, 1.0)
	var said: Array[String] = [panel.pilot.text, panel.view.text, panel.ships.text, panel.time.text]
	var problem: String = ""
	if said != ["Pilot 3", "From ahead", "2 ships in the mine", "Meltdown 1:23"] or not panel.time.visible:
		problem = "the panel says %s" % [said]
	elif not is_equal_approx(panel.hull_shown(), 0.25) or not is_equal_approx(panel.shield_shown(), 0.5):
		problem = "the bars show %.2f and %.2f" % [panel.hull_shown(), panel.shield_shown()]
	var fill: MeshInstance3D = _box(room, "HullFill")
	var track: MeshInstance3D = _box(room, "HullTrack")
	var left: float = (track.transform * track.get_aabb()).position.x
	if problem == "" and not is_equal_approx((fill.transform * fill.get_aabb()).position.x, left):
		problem = "the hull's bar does not empty towards its name"
	state = _state(1, 1)
	state.hull = -0.5
	state.shield = NAN
	room.show_room(null, state, 1.0)
	if problem == "" and (panel.time.visible or panel.ships.text != "1 ship in the mine"):
		problem = "with one ship and no meltdown it says \"%s\", \"%s\"" % [panel.ships.text, panel.time.text]
	elif problem == "" and (panel.hull_shown() != 0.0 or panel.shield_shown() != 0.0):
		problem = "a ship with nothing left shows %.2f and %.2f" % [panel.hull_shown(), panel.shield_shown()]
	state.hull = 1.0
	state.view = "sideways"
	room.show_room(null, state, 1.0)
	if problem == "" and (panel.hull_shown() != 1.0 or panel.view.visible):
		problem = "a full hull shows %.2f, an unknown view \"%s\"" % [panel.hull_shown(), panel.view.text]
	room.free()
	return problem


func test_the_stick_line_speaks_of_the_next_pilot_only_with_two_or_more() -> String:
	var room: WatchRoom = WatchRoom.new()
	var read: Array[bool] = []
	for left: int in [1, 2, 3, 1]:
		room.show_room(null, _state(1, left), 1.0)
		if not room.panel.stick.text.contains("view"):
			read.clear()
			break
		read.append(room.panel.stick.text.contains("pilot"))
	room.free()
	return "" if read == [false, true, true, false] else "the pilot is named for 1, 2, 3 and 1 ships: %s" % [read]


## Every line, at its longest, keeps inside the panel, clear of its neighbours
## and the bars, and is no smaller to the eye than the end screens' prompt.
func test_the_words_fit_the_panel_and_are_large_enough() -> String:
	var room: WatchRoom = WatchRoom.new()
	var board: AABB = _box(room, "Panel").transform * _box(room, "Panel").get_aabb()
	var problem: String = ""
	for view: String in WatchRoomLook.VIEWS:
		room.show_room(null, _state(4, 3, 599.0, view), 1.0)
		var spans: Array[Array] = []
		for bar: String in ["HullTrack", "ShieldTrack"]:
			var track: AABB = _box(room, bar).transform * _box(room, bar).get_aabb()
			spans.append([bar, track.position.y + track.size.y * 0.5, Vector2(track.position.x, track.end.x)])
		for label: Label3D in room.parts.labels:
			var seen: float = label.font_size * label.pixel_size / -label.position.z
			if problem == "" and seen < END_SCREEN_TEXT:
				problem = "%s is smaller than the end screens' prompt (%.4f)" % [label.name, seen]
			if label.name == WatchRoom.NO_PICTURE_NAME:
				continue
			var half: float = label.font_size * label.pixel_size * 0.5
			var span: Vector2 = _span(label)
			if problem == "" and (span.x < board.position.x or span.y > board.end.x \
					or label.position.y - half < board.position.y or label.position.y + half > board.end.y):
				problem = "\"%s\" hangs over the panel's edge" % label.text
			for other: Array in spans:
				var across: Vector2 = other[2]
				if problem == "" and absf(label.position.y - float(other[1])) < half * 2.0 \
						and span.x < across.y + 0.02 and across.x < span.y + 0.02:
					problem = "\"%s\" touches %s" % [label.text, other[0]]
			spans.append([label.name, label.position.y, span])
	room.free()
	return problem


func test_everything_follows_the_fade_over_the_fade_quad() -> String:
	var room: WatchRoom = WatchRoom.new()
	var problem: String = ""
	for texture: Texture2D in [null, _texture()]:
		for fade: float in [0.3, 1.0, 0.6]:
			room.show_room(texture, _state(2, 2, 30.0), fade)
			for box: MeshInstance3D in room.parts.boxes:
				var material: StandardMaterial3D = box.material_override as StandardMaterial3D
				if problem == "" and not is_equal_approx(material.albedo_color.a, fade):
					problem = "%s stands at %.2f in a fade of %.2f" % [box.name, material.albedo_color.a, fade]
				elif problem == "" and (not material.no_depth_test or material.render_priority <= FadeOverlay.RENDER_PRIORITY \
						or material.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED \
						or material.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA):
					problem = "%s does not draw over the fade, unshaded" % box.name
			for label: Label3D in room.parts.labels:
				if problem == "" and (not is_equal_approx(label.modulate.a, fade) or not label.no_depth_test \
						or label.render_priority <= FadeOverlay.RENDER_PRIORITY):
					problem = "%s does not follow the fade" % label.name
	if problem == "" and not is_equal_approx(room.opacity(), 0.6):
		problem = "the room says it stands at %.2f" % room.opacity()
	room.free()
	return problem


## Nothing tests depth, so the sort alone decides what covers what: the farther
## middle, less the `sorting_offset`, is drawn first. It has to hold wherever the
## head is, and the pilot's hands, sorted by their distance, stay in front.
func test_a_part_covers_what_is_behind_it_wherever_the_head_is() -> String:
	var room: WatchRoom = WatchRoom.new()
	var order: Array[Array] = [["Floor", "Roof"], ["Back"], ["Side"], ["Desk", "Lamp", "Rack"], ["Bezel", "Panel", "RackLight"],
		["Screen", "HullTrack", "ShieldTrack"], ["HullFill", "ShieldFill"], ["Pilot", "View", "Ships", "Time", "Stick",
		"HullName", "ShieldName", WatchRoom.NO_PICTURE_NAME]]
	var problem: String = ""
	for eye: Vector3 in [Vector3.ZERO, Vector3(1.0, 0.5, -1.0), Vector3(-1.0, -0.5, 1.0)]:
		var nearest: float = INF
		for layer: Array in order:
			var keys: Array[float] = []
			for part: Node in room.get_children():
				var kind: String = String(part.name).rstrip("0123456789")
				if layer.has(kind):
					var drawn: GeometryInstance3D = part as GeometryInstance3D
					keys.append(drawn.position.distance_to(eye) - drawn.sorting_offset)
			if problem == "" and (keys.is_empty() or keys.max() >= nearest):
				problem = "from %s, one of %s is drawn under what it should cover" % [eye, layer]
			nearest = INF if keys.is_empty() else keys.min()
		if problem == "" and nearest <= 2.0:
			problem = "from %s the words are drawn over the pilot's hands" % eye
	room.free()
	return problem


## The view is never moved, and only the bars' fills change with time (CMF-3, CMF-8).
func test_nothing_in_the_room_moves_and_no_camera_is_touched() -> String:
	var rig: Node3D = Node3D.new()
	var room: WatchRoom = WatchRoom.new()
	rig.add_child(room)
	var before: Dictionary[Node, Transform3D] = {}
	for part: Node in room.get_children():
		before[part] = (part as Node3D).transform
	for frame: int in 30:
		var state: WatchRoomState = _state(1 + frame % 4, 1 + frame % 3, 90.0 - frame, WatchRoomLook.VIEWS[frame % 3])
		state.hull = 1.0 - frame * 0.03
		room.show_room(_texture() if frame % 2 == 0 else null, state, minf(frame * 0.1, 1.0))
	var problem: String = ""
	for part: Node in room.get_children():
		if not before.has(part):
			problem = "%s was made while the room played" % part.name
		elif not String(part.name).contains("Fill") and (part as Node3D).transform != before[part]:
			problem = "%s moved" % part.name
	if rig.transform != Transform3D.IDENTITY or room.transform != Transform3D.IDENTITY:
		problem = "the room moved its parent or itself"
	elif not room.find_children("*", "Camera3D", true, false).is_empty():
		problem = "the room holds a camera"
	rig.free()
	return problem
