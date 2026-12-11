extends RefCounted

## Where the `reactor` skin lies (#1985, part 3b of #1945; SKN-1, SKN-6, ARC-3):
## by `SkinObjectUV` in metres of the reactor's own space, darkened on the wreck
## by `skin_shade`, the arrow up and the F unmirrored on every side, each part
## laid where it rests. Separate from `test_skin_reactor.gd` so that file has
## room for the target's own follow-ups (#2069).

const ObjectUVTest := preload("res://tests/test_skin_object_uv.gd")
const SHADER: String = "res://view/skin_object.gdshader"
const RADIUS_M: float = 2.5


## A reactor view of the shipped look, placed and shown live or wrecked.
func _view(wreck: bool) -> ReactorView:
	var view: ReactorView = ReactorView.new()
	view.show_state(Vector3(1.0, 2.0, 3.0), RADIUS_M, 0.0 if wreck else 1.0, wreck, 60.0)
	return view


## The shader lays the pack by the object rule in metres of the reactor's own
## space and darkens it by `skin_shade`; the core and flames use no skin.
func test_the_shader_lays_the_pack_by_the_object_rule_and_shades_the_wreck() -> String:
	var shader: String = FileAccess.get_file_as_string(SHADER)
	for line: String in ["#include \"%s\"" % SkinObjectUV.SHADER_INCLUDE,
			"object_metres = (part * VERTEX + rest_origin) * length(world_x);",
			"object_normal = transpose(to_part) * NORMAL;",
			"vec2 skin_uv = skin_object_uv(object_metres, outward) / skin_tile;",
			"texture(skin_albedo, skin_uv).rgb * skin_shade : albedo_color;",
			"EMISSION = texture(skin_emission, skin_uv).rgb * skin_shade;",
			"mix(roughness, texture(skin_roughness, skin_uv).g, skin_shade)"]:
		if not shader.contains(line):
			return "the reactor shader lacks \"%s\"" % line
	for file: String in ["res://view/reactor_view.gd", "res://view/reactor_flames.gd"]:
		if FileAccess.get_file_as_string(file).contains("Skins."):
			return "%s reads the skin pack" % file
	return ""


## The test picture as a viewer outside each side of the machine sees it,
## where the shader lays it: the rib facing that way, its outer face in metres
## of the reactor's own space. The arrow is up and the F reads unmirrored on
## every side; on the top cap the arrow points to the reactor's -Z.
func test_the_test_picture_reads_right_on_every_side_of_the_reactor() -> String:
	var view: ReactorView = _view(false)
	var machine: ReactorMachine = view.machine()
	var checker: ObjectUVTest = ObjectUVTest.new()
	var tile: float = float(Skins.slot_list()["targets"][Skins.REACTOR_TARGET]["tile_m"])
	var picture: Image = SkinTestImage.image()
	var parts: Array[MeshInstance3D] = machine.ribs().duplicate()
	parts.append(machine.top_cap())
	var sides: Dictionary = ObjectUVTest.SIDES.duplicate()
	sides["top"] = Vector3.UP
	var problem: String = ""
	for what: String in sides:
		var facing: Vector3 = sides[what]
		var best: Dictionary = {}
		for part: MeshInstance3D in parts:
			var rest: Transform3D = ReactorSkin.rest_of(part)
			var arrays: Array = (part.mesh as PrimitiveMesh).get_mesh_arrays()
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			for index: int in normals.size():
				var normal: Vector3 = (rest.basis.inverse().transposed() * normals[index]).normalized()
				if best.is_empty() or normal.dot(facing) > float(best["dot"]):
					best = {"dot": normal.dot(facing), "normal": normal, "at": rest * points[index] * RADIUS_M}
		if problem == "" and float(best["dot"]) < 0.99:
			problem = "%s: no part of the reactor faces %s" % [what, facing]
		if problem == "":
			problem = checker._seen_reads_right(picture, best["at"], best["normal"], checker._viewer(facing), tile, what)
	view.free()
	return problem


## The parts are laid where they rest in the reactor's space: the ribs and
## pipes where they are drawn, and the wreck's knocked cap where it sat, so
## its picture tilts with it rather than sliding over it.
func test_each_part_is_laid_where_it_rests_and_the_knocked_cap_keeps_its_picture() -> String:
	var view: ReactorView = _view(false)
	var machine: ReactorMachine = view.machine()
	var problem: String = ""
	var parts: Array[MeshInstance3D] = machine.ribs().duplicate()
	parts.append_array(machine.pipes())
	for part: MeshInstance3D in parts:
		if problem == "" and not ReactorSkin.rest_of(part).is_equal_approx(part.transform):
			problem = "%s is laid at %s, drawn at %s" % [part.name, ReactorSkin.rest_of(part), part.transform]
	var intact: Transform3D = machine.top_cap().transform
	if problem == "" and not ReactorSkin.rest_of(machine.top_cap()).is_equal_approx(intact):
		problem = "the intact top cap is laid away from where it is drawn"
	view.show_state(view.position, RADIUS_M, 0.0, true, 60.0)
	if problem == "" and machine.top_cap().transform.is_equal_approx(intact):
		problem = "the wreck's cap did not move"
	if problem == "" and not ReactorSkin.rest_of(machine.top_cap()).is_equal_approx(intact):
		problem = "the knocked cap's picture did not stay with it"
	view.free()
	return problem
