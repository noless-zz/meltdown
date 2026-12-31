extends RefCounted

## The look of a teammate in a home base (#3298; ARC-4, SKN-1, SKN-2, CRW-2): the
## file and what it refuses, a colour no miner wears for each number, numbers that
## read the right way round from ahead and from behind, and the skin pack on the suit.


func _shipped() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(BasePilotLook.FILE))


func test_the_shipped_file_is_read_and_a_broken_one_names_its_field() -> String:
	if BasePilotLook.new().error != "":
		return BasePilotLook.new().error
	var breaks: Dictionary[String, Callable] = {
		"colours": func(data: Dictionary) -> void: (data["colours"] as Array).pop_back(),
		"paints.visor": func(data: Dictionary) -> void: data["paints"].erase("visor"),
		"times.fade_s": func(data: Dictionary) -> void: data["times"]["fade_s"] = 9.0,
		"times.near_gone_m": func(data: Dictionary) -> void: data["times"]["near_gone_m"] = 0.3,
		"near_full_m": func(data: Dictionary) -> void: data["times"].merge({"near_gone_m": 0.9}, true),
		"frame.neck_m": func(data: Dictionary) -> void: data["frame"]["neck_m"] = [0, 1],
		"pieces[0]": func(data: Dictionary) -> void: data["pieces"][0]["bone"] = "tail",
		"numbers[1]": func(data: Dictionary) -> void: data["numbers"][1]["side"] = "top",
	}
	for field: String in breaks:
		var data: Dictionary = _shipped()
		breaks[field].call(data)
		var error: String = BasePilotLook.new(JSON.stringify(data)).error
		if not error.contains(field):
			return "with %s broken it says \"%s\"" % [field, error]
	return "" if BasePilotLook.new("[]").error != "" else "a list is read"


func test_a_broken_file_draws_nobody_and_stops_nothing() -> String:
	var room: HubRoom = HubRoom.new()
	var view: BasePilots = BasePilots.new(room, BasePilotLook.new("{}"))
	view.show_pilots({2: [Transform3D.IDENTITY, Transform3D.IDENTITY, Transform3D.IDENTITY]}, {2: 2}, Vector3.ZERO, 0.1)
	var count: int = view.get_child_count()
	view.free()
	room.free()
	return "" if count == 0 else "%d bodies" % count


## In plain colour distance; the miners' own four are 0.34 and more apart.
func test_no_pilot_wears_a_miners_or_another_pilots_colour() -> String:
	var look: BasePilotLook = BasePilotLook.new()
	var worn: Array[Color] = []
	var crowd: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://view/hub_tavern_crowd.json"))
	for role: String in crowd["roles"]:
		worn.append(HubRoomValues.color(crowd["roles"][role]))
	for number: int in range(1, 5):
		var own: Color = look.colour(number)
		for other: Color in worn:
			var apart: float = Vector3(own.r - other.r, own.g - other.g, own.b - other.b).length()
			if apart < 0.3:
				return "pilot %d's %s is %.2f from %s" % [number, own, apart, other]
		worn.append(own)
	return ""


## 1 is the two bars on the reader's right: from ahead that is -x, from behind +x.
func test_the_number_reads_unmirrored_on_chest_and_back() -> String:
	if BasePilotMesh.DIGITS[1] != 0b110 or BasePilotMesh.SEGMENTS[1].x != 1.0 or BasePilotMesh.SEGMENTS[2].x != 1.0:
		return "a 1 is not the two right bars"
	var arrays: Array = BasePilotMesh.build(BasePilotLook.new()).surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bars: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var seen: Vector2i = Vector2i.ZERO
	for i: int in points.size():
		if not int(bars[i].x) in [2, 3]:
			continue
		var front: bool = points[i].z < 0.0
		if (points[i].x > 0.0) == front:
			return "a right bar on the %s is at %s" % ["chest" if front else "back", points[i]]
		seen += Vector2i(1, 0) if front else Vector2i(0, 1)
	return "" if seen.x > 0 and seen.y > 0 else "the numbers are on %s" % seen


## Every pilot shares the mesh: the number and colour are the material's.
func test_each_number_has_its_own_bars_and_colour() -> String:
	var look: BasePilotLook = BasePilotLook.new()
	var made: ShaderMaterial = BasePilotMesh.material(look, false)
	for number: int in range(1, 5):
		BasePilotMesh.paint(made, look, number)
		var colours: PackedVector3Array = made.get_shader_parameter("paints")
		var own: Color = look.colour(number)
		if made.get_shader_parameter("number_bars") != BasePilotMesh.DIGITS[number] or colours[0] != Vector3(own.r, own.g, own.b):
			return "pilot %d wears %s with bars %d" % [number, colours[0], made.get_shader_parameter("number_bars")]
		if colours.size() != 6:
			return "%d paints for the shader's 6" % colours.size()
	return ""


func test_both_shaders_take_the_miners_pack_on_the_suit_alone() -> String:
	var text: String = FileAccess.get_file_as_string("res://view/base_pilot.gdshaderinc")
	if not text.contains("suit = painted < 2 ? 1.0 : 0.0;") or not text.contains("ALBEDO = tint * mix(suit_floor, 1.0, light);"):
		return "the pack is not laid as the crew's"
	Skins.apply(Skins.DEFAULT_ID)
	var made: Array[ShaderMaterial] = [BasePilotMesh.material(BasePilotLook.new(), false), BasePilotMesh.material(BasePilotLook.new(), true)]
	var reason: String = Skins.apply("retro")
	var problem: String = reason
	for each: ShaderMaterial in made:
		if problem == "" and (not bool(each.get_shader_parameter("skin_use_albedo"))
				or each.get_shader_parameter("skin_albedo") != Skins.texture("miners.albedo")):
			problem = "a suit does not follow the pack"
	Skins.apply(Skins.DEFAULT_ID)
	if problem == "" and bool(made[0].get_shader_parameter("skin_use_albedo")):
		problem = "the pack stays on"
	return problem
