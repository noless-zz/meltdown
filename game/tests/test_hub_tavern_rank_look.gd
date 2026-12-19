extends RefCounted

## A miner's rank shows on the miner (#2593, part of #2550; CRW-1, CRW-2, ARC-4,
## decision record 0017): as many bars as the rank beside the role badge, in the
## rank's colour, all from the crowd file; tall enough to read from the seat; and
## a far miner's stand-in shows the rank's colour.

const CROWD_FILE: String = "res://view/hub_tavern_crowd.json"
const FIGURE_SHADER: String = "res://view/hub_tavern_figure.gdshader"
const FIXTURE: String = "res://tests/fixtures/pre_rank_profile.json"
const CHECK: GDScript = preload("res://acceptance/checks/crew_ranks_check.gd")
const SEATS: Array[float] = [0.0, 0.45, 0.72, 1.0]


func _shipped() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(CROWD_FILE))


func _role_ids() -> Array[String]:
	return CrewRoles.parse_json(FileAccess.get_file_as_string(CrewRoles.ROLES_FILE)).ids


## The marks (badge number, lowest rank) of the vertices the shader leaves
## standing for `custom`, each with how many boxes' worth it has.
func _standing(mesh: ArrayMesh, custom: Color) -> Dictionary[Vector2i, int]:
	var kept: Dictionary[Vector2i, int] = {}
	for mark: Vector2 in mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2] as PackedVector2Array:
		var own: Vector2i = Vector2i(mark.round())
		if (own.x == 0 or own.x == HubTavernBadges.badge_of(custom.a)) and own.y <= HubTavernBadges.rank_of(custom.a):
			kept[own] = kept.get(own, 0) + 1
	return kept


func test_every_rank_and_role_wears_its_bars_and_its_badge() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	if spec.error != "":
		return "the shipped crowd file is refused: %s" % spec.error
	if spec.ranks.colours.size() != CrewRanks.shipped().count():
		return "%d ranks in the crowd file, %d in the game" % [spec.ranks.colours.size(), CrewRanks.shipped().count()]
	var mesh: ArrayMesh = HubTavernFigureMesh.build(spec)
	for role: String in _role_ids():
		for rank: int in range(0, CrewRanks.shipped().count() + 1):
			for seat: float in SEATS:
				var custom: Color = spec.custom(role, seat, rank)
				if HubTavernBadges.badge_of(custom.a) != spec.badges.number(role) or HubTavernBadges.rank_of(custom.a) != rank \
						or not is_equal_approx(HubTavernBadges.seat_of(custom.a), seat):
					return "%s of rank %d on a %.2f m seat reads badge %d, rank %d, seat %.3f" % [role, rank, seat,
						HubTavernBadges.badge_of(custom.a), HubTavernBadges.rank_of(custom.a), HubTavernBadges.seat_of(custom.a)]
				if not Color(custom.r, custom.g, custom.b).is_equal_approx(spec.role_color(role)):
					return "rank %d changed %s's uniform to %s" % [rank, role, custom]
			var kept: Dictionary[Vector2i, int] = _standing(mesh, spec.custom(role, 0.0, rank))
			if not kept.has(Vector2i(spec.badges.number(role), 0)):
				return "%s of rank %d lost its role badge" % [role, rank]
			# A box is 24 vertices; the plate shares rank 1's mark with the first bar.
			var boxes: int = 0
			for mark: Vector2i in kept:
				boxes += kept[mark] / 24 if mark.y > 0 else 0
			if boxes != (rank + 1 if rank > 0 else 0) or spec.ranks.worn(rank).size() != boxes:
				return "%s of rank %d shows %d pieces: a plate and %d bars expected" % [role, rank, boxes, rank]
	if spec.ranks.shown(99) != CrewRanks.shipped().count():
		return "a rank past the last shows as %d" % spec.ranks.shown(99)
	return ""


## Bars stand apart from each other, on the plate, clear of every role's badge.
func test_the_bars_stand_apart_beside_the_badge() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var plate: Rect2 = _front(spec.ranks.plate)
	for i: int in spec.ranks.bars.size():
		var bar: Rect2 = _front(spec.ranks.bars[i])
		if not plate.encloses(bar):
			return "bar %d is off the plate" % (i + 1)
		for j: int in i:
			if bar.grow(0.004).intersects(_front(spec.ranks.bars[j]).grow(0.004)):
				return "bars %d and %d run together" % [j + 1, i + 1]
	for role: String in spec.badges.order:
		for piece: Dictionary in spec.badges.pieces[role]:
			if plate.intersects(_front(piece)):
				return "the rank covers %s's badge" % role
	for i: int in spec.ranks.colours.size():
		for j: int in i:
			if spec.ranks.colours[i].is_equal_approx(spec.ranks.colours[j]):
				return "ranks %d and %d share a colour" % [j + 1, i + 1]
	return ""


func _front(piece: Dictionary) -> Rect2:
	var size: Vector3 = piece["size"]
	var centre: Vector3 = piece["centre"]
	return Rect2(centre.x - size.x / 2.0, centre.y - size.y / 2.0, size.x, size.y)


func test_the_bars_read_from_the_seat_at_the_nearest_seated_miner() -> String:
	var room: HubRoom = HubRoom.new()
	var deg: float = CHECK.nearest_bar_deg(room.crowd)
	room.free()
	return "" if deg >= CHECK.MIN_BAR_DEG else "the bars are %.2f° tall, under %.2f°" % [deg, CHECK.MIN_BAR_DEG]


func test_the_far_stand_in_shows_the_rank_colour() -> String:
	var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.load_shipped()
	var far: Array = HubTavernFigureMesh.build(spec, spec.hall.stand_in).surface_get_arrays(0)
	var paints: PackedVector2Array = far[Mesh.ARRAY_TEX_UV]
	var marks: PackedVector2Array = far[Mesh.ARRAY_TEX_UV2]
	var patches: int = 0
	for i: int in paints.size():
		if roundi(paints[i].x) == HubTavernCrowdSpec.RANK:
			patches += 1
			if roundi(marks[i].y) != 1:
				return "a miner without a rank would show the stand-in's rank patch"
		elif roundi(marks[i].y) != 0:
			return "a piece of the stand-in other than its rank patch hides by rank"
	if patches == 0:
		return "the stand-in shows no rank colour"
	var told: PackedVector3Array = HubTavernFigureMesh.material(spec).get_shader_parameter("rank_paints")
	for i: int in spec.ranks.colours.size():
		var colour: Color = spec.ranks.colours[i]
		if not told[i + 1].is_equal_approx(Vector3(colour.r, colour.g, colour.b)):
			return "the material draws rank %d in %s, not %s" % [i + 1, told[i + 1], colour]
	var shader: String = FileAccess.get_file_as_string(FIGURE_SHADER)
	for line: String in ["uniform vec3 rank_paints[%d];" % (HubTavernRanks.MAX_RANKS + 1), "|| UV2.y > own_rank + 0.5) {",
			"tint = rank_paints[int(own_rank)];"]:
		if not shader.contains(line):
			return "the figure shader lacks \"%s\"" % line
	return ""


## The saved crew's ranks reach the figures, and a new rank redraws its miner.
func test_the_crew_is_seated_with_its_ranks() -> String:
	var profile: Profile = ProfileStore.new(FIXTURE).load_profile()
	var room: HubRoom = HubRoom.new()
	var roles: Array[String] = CrewRoster.roles_of(profile)
	var ranks: Array[int] = CrewRoster.ranks_of(profile)
	room.seat_crew(roles, ranks)
	room.crowd.settle()
	var problem: String = CHECK.worn_problem(room.crowd, profile)
	ranks[0] = ranks[0] % 4 + 1
	room.seat_crew(roles, ranks)
	if problem == "" and room.crowd.settled():
		problem = "a miner's new rank is not drawn"
	room.crowd.settle()
	if problem == "" and HubTavernBadges.rank_of(room.crowd.writes.looks[0].a) != ranks[0]:
		problem = "the first miner is still drawn with rank %d" % HubTavernBadges.rank_of(room.crowd.writes.looks[0].a)
	room.seat_crew(roles)
	if problem == "" and HubTavernBadges.rank_of(room.crowd.customs[0].a) != 0:
		problem = "a crew given no ranks shows some"
	room.free()
	return problem


func test_bad_ranks_are_refused_with_the_field_named() -> String:
	var cases: Array[Array] = [
		[func(d: Dictionary) -> void: d.erase("ranks"), "ranks"],
		[func(d: Dictionary) -> void: d["ranks"]["stars"] = 1, "ranks.stars"],
		[func(d: Dictionary) -> void: d["ranks"]["colours"] = [], "ranks.colours"],
		[func(d: Dictionary) -> void: d["ranks"]["colours"][1] = [2, 0, 0], "ranks.colours[1]"],
		[func(d: Dictionary) -> void: (d["ranks"]["bars"] as Array).pop_back(), "ranks.bars"],
		[func(d: Dictionary) -> void: d["ranks"]["bars"][2]["paint"] = "badge", "ranks.bars[2].paint"],
		[func(d: Dictionary) -> void: d["ranks"]["plate"]["part"] = "thigh", "ranks.plate.part"],
		[func(d: Dictionary) -> void: d["figure"]["paints"]["rank"] = [1, 1, 1], "figure.paints"],
	]
	for case: Array in cases:
		var data: Dictionary = _shipped()
		(case[0] as Callable).call(data)
		var spec: HubTavernCrowdSpec = HubTavernCrowdSpec.parse(JSON.stringify(data))
		if spec.error == "" or not spec.error.contains(case[1]):
			return "a file breaking %s gave \"%s\"" % [case[1], spec.error]
	return ""
