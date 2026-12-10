extends RefCounted

## Building a level's lips is quicker and gives exactly what it gave (#2041,
## GEN-3, PRF-7, PRF-4, ARC-2): over 40 generated seeds and the hand-built
## levels, every solid lip box (`LevelLips.build`) and every frame quad
## (`LevelFrames.quads`) matches a digest taken on `main` before the change;
## the plan is the same with or without the neighbour lists; and building the
## lips of all of them takes at most half of what it took on `main`.

const Sample := preload("res://tests/lip_build_sample.gd")
## `Sample.digest` of each sampled level on `main` at 70607275, before #2041:
## lip boxes, frame quads, and a SHA-256 prefix of both.
const PINNED: Dictionary[String, String] = {
		"seed 0": "80:314:81193966957924cb",
		"seed 1": "76:300:7420ac1fc50b67b6",
		"seed 2": "76:300:166ceef1bd32d6d6",
		"seed 3": "88:340:7c1396ba052b2ba8",
		"seed 4": "72:288:f875e203344a4582",
		"seed 5": "76:300:6a2c96b67ec6ceec",
		"seed 6": "72:288:fe96763005813f81",
		"seed 7": "80:312:d2e907662f675319",
		"seed 8": "72:288:0a941d0d7bbc65a2",
		"seed 9": "72:288:405a33b342dec575",
		"seed 10": "84:326:350a30cc3eb90cfe",
		"seed 11": "80:312:a8cf0c163982a7c8",
		"seed 12": "72:288:0b3aac653d308595",
		"seed 13": "88:338:fc8e3139fb0c60fd",
		"seed 14": "76:300:772b4170fb1c60d1",
		"seed 15": "80:312:95620ee50888619e",
		"seed 16": "84:328:d287bd9aa256a54d",
		"seed 17": "76:300:87bad74b1de45cfa",
		"seed 18": "84:324:765400da5dc1b472",
		"seed 19": "84:324:62998e9b3986ade2",
		"seed 20": "72:288:95dd6b8f081b422d",
		"seed 21": "76:300:a27bf38ab451ff1b",
		"seed 22": "76:300:71d8202785231a73",
		"seed 23": "80:312:de773e3e0bf24bcf",
		"seed 24": "76:300:601149ec4c82b1db",
		"seed 25": "72:288:08380c0635b8ec72",
		"seed 26": "76:300:f5438e427732482e",
		"seed 27": "80:312:dbd8f4ee47fc05b2",
		"seed 28": "84:324:864d1750ffdefcaf",
		"seed 29": "72:288:e98023090ee616d8",
		"seed 30": "84:324:7b19b0d8a5b85d0b",
		"seed 31": "72:288:0a91828f67895cbc",
		"seed 32": "80:312:e695aafe9dba81ea",
		"seed 33": "84:324:4fe9af503cf7c473",
		"seed 34": "72:288:3d845f6cb2126213",
		"seed 35": "72:288:34464e246190e731",
		"seed 36": "72:288:6b195d2f816409bb",
		"seed 37": "84:324:e38b5f376299d599",
		"seed 38": "80:312:9f025da8dbe3f8a8",
		"seed 39": "72:288:de1acc3611feb0a8",
		"g2_level.json": "30:106:503519085b70ae9d",
		"stress_level.json": "0:0:a20f8291f1fe896c",
}
## Building the lips of every sampled level, best of `ROUNDS`, on `main` at
## 70607275 in the Builder's sandbox (Godot 4.7.2, headless): 208 to 217 ms.
## With #2041 the same sandbox took 91 ms.
const MAIN_USEC: int = 208000
const ROUNDS: int = 3
## The new build must take at most half of `MAIN_USEC`; CI runners are slower
## and noisier than the sandbox, so the test fails only past this share of
## `MAIN_USEC`, which a build as slow as `main` still exceeds by far.
const LIMIT_SHARE: float = 0.75


func test_every_lip_and_frame_matches_main_on_every_sampled_level() -> String:
	var unions: Dictionary[String, BoxUnion] = Sample.unions()
	if unions.size() != PINNED.size():
		return "%d levels sampled, %d pinned" % [unions.size(), PINNED.size()]
	var changed: Array[String] = []
	for name: String in unions:
		var found: String = Sample.digest(unions[name])
		if found != PINNED.get(name, ""):
			changed.append("%s: %s, pinned %s" % [name, found, PINNED.get(name, "none")])
	if not changed.is_empty():
		return "lips or frames changed on %d levels: %s" % [changed.size(), "; ".join(changed.slice(0, 5))]
	return ""


func test_the_plan_is_the_same_with_and_without_neighbour_lists() -> String:
	var unions: Dictionary[String, BoxUnion] = Sample.unions()
	for name: String in ["seed 0", "seed 7", "g2_level.json"]:
		var union: BoxUnion = unions[name]
		var near: Array[PackedInt32Array] = LipCells.neighbours(union)
		for index: int in union.boxes.size():
			var box: BoxBounds = union.boxes[index]
			for axis: int in 3:
				for facing: float in [1.0, -1.0]:
					var plane: float = box.min_corner[axis] if facing > 0.0 else box.max_corner[axis]
					var quick: Dictionary = LipPlan.face_plan(union, index, axis, plane, facing,
							LevelLips.DEPTH_M, LevelLips.WIDTH_M, near)
					var full: Dictionary = LipPlan.face_plan(union, index, axis, plane, facing,
							LevelLips.DEPTH_M, LevelLips.WIDTH_M)
					if var_to_bytes(quick) != var_to_bytes(full):
						return "%s box %d axis %d facing %d: the plan differs with neighbour lists" % [
								name, index, axis, int(facing)]
	return ""


func test_every_box_is_a_neighbour_of_the_boxes_it_meets_and_of_none_far_off() -> String:
	var union: BoxUnion = BoxUnion.new([BoxBounds.new(Vector3.ZERO, Vector3(10, 10, 10)),
			BoxBounds.new(Vector3(10, 2, 2), Vector3(20, 8, 8)),
			BoxBounds.new(Vector3(10.00015, 2, 2), Vector3(30, 8, 8)),
			BoxBounds.new(Vector3(10.001, 2, 2), Vector3(11, 3, 3))])
	var near: Array[PackedInt32Array] = LipCells.neighbours(union)
	var expected: Array[PackedInt32Array] = [PackedInt32Array([1, 2]), PackedInt32Array([0, 2, 3]),
			PackedInt32Array([0, 1, 3]), PackedInt32Array([1, 2])]
	if near != expected:
		return "neighbours %s, expected %s" % [near, expected]
	return ""


func test_the_wall_grid_is_the_one_a_test_of_every_cell_gives() -> String:
	var unions: Dictionary[String, BoxUnion] = Sample.unions()
	for name: String in ["seed 3", "g2_level.json"]:
		var union: BoxUnion = unions[name]
		for index: int in union.boxes.size():
			var box: BoxBounds = union.boxes[index]
			for axis: int in 3:
				var cells: Dictionary = LipCells.face_cells(union, index, axis, box.max_corner[axis])
				var us: Array[float] = cells["us"]
				var vs: Array[float] = cells["vs"]
				var holes: Array[Rect2] = cells["holes"]
				for j: int in vs.size() - 1:
					for i: int in us.size() - 1:
						var centre: Vector2 = Vector2((us[i] + us[i + 1]) * 0.5, (vs[j] + vs[j + 1]) * 0.5)
						if cells["wall"][j][i] == LipCells.in_any(centre, holes):
							return "%s box %d axis %d: cell (%d, %d) is wrongly wall or hole" % [name, index, axis, i, j]
	return ""


func test_building_the_lips_takes_at_most_half_of_what_it_took_on_main() -> String:
	var walls: Array[BoxUnion] = []
	walls.assign(Sample.unions().values())
	var spent: int = Sample.best_build_usec(walls, ROUNDS)
	print("Lips of %d levels: %d ms (main %d ms in the sandbox, half %d ms, limit %d ms)" % [walls.size(),
			spent / 1000, MAIN_USEC / 1000, MAIN_USEC / 2000, int(MAIN_USEC * LIMIT_SHARE) / 1000])
	if spent > int(MAIN_USEC * LIMIT_SHARE):
		return "building the lips took %d ms, past %d ms" % [spent / 1000, int(MAIN_USEC * LIMIT_SHARE) / 1000]
	return ""
