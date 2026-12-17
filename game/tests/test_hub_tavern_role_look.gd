extends RefCounted

## A miner's job shows on the miner (#2539, part 4 of #2519; CRW-1, CRW-2,
## ARC-4): every crew role wears a uniform in its colour, jacket and trousers,
## and a chest badge whose shape is its own, all from the crowd file; a far
## miner's stand-in keeps the role colour; and the badge reaches the shader
## beside the seat height without either spoiling the other.

const CROWD_FILE: String = "res://view/hub_tavern_crowd.json"
const ROLES_FILE: String = "res://data/crew/roles.json"
const FIGURE_SHADER: String = "res://view/hub_tavern_figure.gdshader"


func _role_ids() -> Array[String]:
	var ids: Array[String] = []
	for role: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(ROLES_FILE))["roles"]:
		ids.append(str(role["id"]))
	return ids


func _shipped() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(CROWD_FILE))


func _role_painted(paint: int) -> bool:
	return paint == HubTavernCrowdSpec.MAX_PAINTS or paint == HubTavernCrowdSpec.ROLE_DARK


func test_every_role_has_a_uniform_colour_and_a_badge() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	if spec.error != "":
		return "the shipped crowd file is refused: %s" % spec.error
	var ids: Array[String] = _role_ids()
	if ids.is_empty():
		return "no roles in %s" % ROLES_FILE
	for id: String in ids:
		if not spec.roles.has(id):
			return "role %s has no uniform colour in the crowd file" % id
		if spec.badges.number(id) == 0 or (spec.badges.pieces[id] as Array).is_empty():
			return "role %s wears no badge" % id
	if spec.role_dark_share >= 1.0:
		return "the trousers are the jacket's own shade: role_dark_share is %s" % spec.role_dark_share
	return ""


## The uniform is the jacket (the chest and arms) and the trousers (both
## thighs), not only the shirt: every one of those pieces wears the role.
func test_the_uniform_is_jacket_and_trousers_in_the_role_colour() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var thighs: int = 0
	var jacket: int = 0
	for piece: Dictionary in spec.pieces:
		var part: String = HubTavernCrowdSpec.PARTS[int(piece["part"])]
		if part == "thigh":
			thighs += 1
			if int(piece["paint"]) != HubTavernCrowdSpec.ROLE_DARK:
				return "a thigh at %s is not the uniform's trousers" % piece["centre"]
		elif part == "upper" and int(piece["paint"]) == HubTavernCrowdSpec.MAX_PAINTS:
			jacket += 1
	if thighs < 2 or jacket < 3:
		return "the uniform has %d jacket pieces and %d trouser legs" % [jacket, thighs]
	return ""


func test_each_role_has_a_badge_of_its_own_shape() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var seen: Dictionary[String, String] = {}
	for id: String in spec.badges.order:
		var outline: Array[String] = []
		for piece: Dictionary in spec.badges.pieces[id]:
			var centre: Vector3 = piece["centre"]
			outline.append("%s %s %s" % [piece["shape"], piece["size"], Vector2(centre.x, centre.y)])
			if centre.z > -0.1 or absf(centre.y - spec.hip) > 0.6:
				return "a piece of %s's badge is not on the chest's front: %s" % [id, centre]
		outline.sort()
		var key: String = ", ".join(outline)
		if seen.has(key):
			return "%s and %s wear the same badge" % [seen[key], id]
		seen[key] = id
	return ""


## The full figure carries every badge, each vertex marked with its badge's
## number; the far stand-in carries none.
func test_the_figure_mesh_marks_each_badge_and_the_stand_in_has_none() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var marks: PackedVector2Array = HubTavernFigureMesh.build(spec).surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	var numbers: Dictionary[int, bool] = {}
	for mark: Vector2 in marks:
		numbers[roundi(mark.x)] = true
	for id: String in spec.badges.order:
		if not numbers.has(spec.badges.number(id)):
			return "the figure mesh has no badge %d for %s" % [spec.badges.number(id), id]
	if not numbers.has(0):
		return "every vertex of the figure is a badge's"
	var far: Array = HubTavernFigureMesh.build(spec, spec.hall.stand_in).surface_get_arrays(0)
	for mark: Vector2 in far[Mesh.ARRAY_TEX_UV2] as PackedVector2Array:
		if roundi(mark.x) != 0:
			return "the stand-in carries badge %d" % roundi(mark.x)
	return ""


func test_a_seat_and_a_badge_share_the_custom_alpha_without_mixing() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var seats: Array[float] = [0.0, 0.45, 0.72, 1.0]
	for id: String in spec.badges.order + ["unknown_role"]:
		for seat: float in seats:
			var custom: Color = spec.custom(id, seat)
			if not Color(custom.r, custom.g, custom.b).is_equal_approx(spec.role_color(id)):
				return "%s's custom data wears %s" % [id, custom]
			if HubTavernBadges.badge_of(custom.a) != spec.badges.number(id):
				return "%s on a %.2f m seat reads badge %d" % [id, seat, HubTavernBadges.badge_of(custom.a)]
			if not is_equal_approx(HubTavernBadges.seat_of(custom.a), seat):
				return "%s on a %.2f m seat reads seat %.3f" % [id, seat, HubTavernBadges.seat_of(custom.a)]
	if spec.badges.number("unknown_role") != 0:
		return "a role the file does not name wears a badge"
	var shader: String = FileAccess.get_file_as_string(FIGURE_SHADER)
	for line: String in ["float own_badge = floor(INSTANCE_CUSTOM.a / badge_stride + 0.25);",
			"float seat = INSTANCE_CUSTOM.a - badge_stride * own_badge;", "if (badge > 0.5 && abs(badge - own_badge) > 0.5) {",
			"tint = INSTANCE_CUSTOM.rgb * role_dark_share;"]:
		if not shader.contains(line):
			return "the figure shader lacks \"%s\"" % line
	var material: ShaderMaterial = HubTavernFigureMesh.material(spec)
	if not is_equal_approx(float(material.get_shader_parameter("badge_stride")), HubTavernBadges.STRIDE) \
			or not is_equal_approx(float(material.get_shader_parameter("role_dark_share")), spec.role_dark_share):
		return "the figure material is not told the badge stride or the trousers' shade"
	return ""


## A far miner, drawn as the hall's stand-in, still wears its role's colour.
func test_the_far_stand_ins_keep_the_role_colour() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var role_pieces: int = 0
	for piece: Dictionary in spec.hall.stand_in:
		role_pieces += 1 if _role_painted(int(piece["paint"])) else 0
	if role_pieces < 2:
		return "the stand-in has %d role-coloured pieces; its jacket and trousers should be" % role_pieces
	var ids: Array[String] = _role_ids()
	var roles: Array[String] = []
	for i: int in 600:
		roles.append(ids[i % ids.size()])
	var room: HubRoom = HubRoom.new()
	room.seat_crew(roles)
	room.crowd.split(Vector3(-20.0, 0.0, 0.0))
	var problem: String = "" if room.crowd.far_count > 0 else "no miner is drawn as a stand-in"
	for slot: int in room.crowd.far_count:
		var place: int = room.crowd.far_places[slot]
		var custom: Color = room.crowd.customs[place]
		if not Color(custom.r, custom.g, custom.b).is_equal_approx(spec.role_color(roles[place])):
			problem = "stand-in %d wears %s, not %s's colour" % [slot, custom, roles[place]]
			break
	room.free()
	return problem


func test_bad_badges_are_refused_with_the_field_named() -> String:
	var cases: Array[Array] = [
		[func(d: Dictionary) -> void: d.erase("badges"), "badges"],
		[func(d: Dictionary) -> void: d["badges"]["juggler"] = d["badges"]["surveyor"], "badges.juggler"],
		[func(d: Dictionary) -> void: d["badges"]["surveyor"] = [], "badges.surveyor"],
		[func(d: Dictionary) -> void: d["badges"]["surveyor"][0]["part"] = "thigh", "badges.surveyor[0].part"],
		[func(d: Dictionary) -> void: d["badges"]["surveyor"][0]["paint"] = "gold", "badges.surveyor[0].paint"],
		[func(d: Dictionary) -> void: d["figure"]["role_dark_share"] = 0.0, "figure.role_dark_share"],
		[func(d: Dictionary) -> void: d["figure"]["paints"]["role_dark"] = [1, 1, 1], "figure.paints"],
	]
	for case: Array in cases:
		var data: Dictionary = _shipped()
		(case[0] as Callable).call(data)
		var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.parse(JSON.stringify(data))
		if spec.error == "" or not spec.error.contains(case[1]):
			return "a file breaking %s gave \"%s\"" % [case[1], spec.error]
	return ""
