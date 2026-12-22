extends RefCounted

## The launch scene's hangar wall in a skin pack (#2725, part of #1945; SKN-1,
## SKN-2, SKN-6, CMF-8): it wears the home base's wall pictures, live, and gives
## them back; `default` and a pack without those pictures leave it plain; the
## picture reads upright and unmirrored from the cockpit; its opacity follows
## `show_at`; the rim, blades and rock never change; and a pack costs no draw
## call and makes nothing while the scene plays. Every test puts `default` back.

const FIXTURES: String = "res://tests/fixtures/skins"


func _view() -> ExitIrisLaunch:
	var view: ExitIrisLaunch = ExitIrisLaunch.new({}, HubRoom.LAYER_BIT)
	view.start(Transform3D(Basis(Vector3.UP, 0.7), Vector3(1.0, 1.6, 2.0)))
	view.show_at(0.5, 1.0)
	return view


func _done(view: ExitIrisLaunch) -> void:
	view.free()
	Skins.apply(Skins.DEFAULT_ID)


## The material a piece is drawn with.
func _drawn_with(piece: GeometryInstance3D) -> Material:
	if piece.material_override != null or not piece is MeshInstance3D:
		return piece.material_override
	return (piece as MeshInstance3D).mesh.surface_get_material(0)


func _pieces(view: ExitIrisLaunch) -> Array[Node]:
	return view.find_children("*", "GeometryInstance3D", true, false)


## The wall's plain look, as built before packs: the hangar's plating colour.
func _plain_problem(view: ExitIrisLaunch) -> String:
	var plain: StandardMaterial3D = _drawn_with(view.wall) as StandardMaterial3D
	if plain == null or view.wall.material_override != null:
		return "the wall is not drawn with its own plain material"
	if not plain.albedo_color.is_equal_approx(ExitIrisHangarLook.shared()["wall_color"]) or plain.albedo_texture != null:
		return "the wall is not the hangar's plating colour (%s)" % plain.albedo_color
	if plain.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED or not plain.no_depth_test \
			or plain.render_priority != ExitIrisLaunch.RENDER_PRIORITY:
		return "the plain wall is no longer drawn unshaded over the covered room"
	return ""


func _dressed_problem(view: ExitIrisLaunch) -> String:
	var dressed: ShaderMaterial = _drawn_with(view.wall) as ShaderMaterial
	if dressed == null or dressed.shader != ExitIrisLaunch.WALL_SHADER:
		return "the wall is not dressed"
	for kind: String in ExitIrisLaunch.SKIN_KINDS:
		# The very texture the base draws with: nothing loaded, no memory added.
		var wanted: Texture2D = Skins.texture("%s.%s" % [Skins.BASE_WALLS_TARGET, kind])
		if wanted == null or dressed.get_shader_parameter("skin_%s" % kind) != wanted \
				or dressed.get_shader_parameter("skin_use_%s" % kind) != true:
			return "the wall does not wear the base's %s picture" % kind
	if not is_equal_approx(float(dressed.get_shader_parameter("skin_tile")), 2.0):
		return "the picture repeats every %s m" % dressed.get_shader_parameter("skin_tile")
	if not is_equal_approx(float(dressed.get_shader_parameter("light")), float(view.look["skin_light"])):
		return "the picture is not lit by the view's own skin_light"
	return ""


func test_only_a_pack_with_base_walls_dresses_the_wall() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var view: ExitIrisLaunch = _view()
	var others: Array = _pieces(view).filter(func(piece: Node) -> bool: return piece != view.wall)
	var before: Array = others.map(_drawn_with)
	var problem: String = "" if others.size() == 3 else "the view has %d pieces beside its wall" % others.size()
	# `tint` gives the base only colour values, so it has no picture to show.
	for pack: String in [Skins.DEFAULT_ID, "tint", "swap", Skins.DEFAULT_ID, "swap", "tint"]:
		var failed: String = Skins.apply(pack, FIXTURES)
		view.show_at(0.5, 1.0)
		if failed == "":
			failed = _dressed_problem(view) if pack == "swap" else _plain_problem(view)
		if failed == "" and others.map(_drawn_with) != before:
			failed = "the rim, the blades or the rock changed"
		if problem == "" and failed != "":
			problem = "under %s: %s" % [pack, failed]
	_done(view)
	return problem


func test_a_view_built_under_a_pack_is_dressed() -> String:
	var problem: String = Skins.apply("swap", FIXTURES)
	var view: ExitIrisLaunch = _view()
	if problem == "":
		problem = _dressed_problem(view)
	Skins.apply(Skins.DEFAULT_ID)
	view.show_at(0.5, 1.0)
	if problem == "":
		problem = _plain_problem(view)
	_done(view)
	return problem


## Right and up as the pilot sees them, taken through the scene's own nodes.
func test_the_picture_reads_upright_from_the_cockpit() -> String:
	var view: ExitIrisLaunch = _view()
	var to_wall: Transform3D = ((view.iris.get_parent() as Node3D).transform * view.wall.transform).affine_inverse()
	var problem: String = ""
	if not (to_wall.basis * Vector3.BACK).is_equal_approx(Vector3.FORWARD):
		problem = "the wall does not face the pilot along its -Z"
	if not ExitIrisLaunch.wall_uv(Vector3.ZERO).is_equal_approx(Vector2.ZERO):
		problem = "the picture is not laid from the iris's middle"
	var right: Vector2 = ExitIrisLaunch.wall_uv(to_wall.basis * Vector3.RIGHT)
	var up: Vector2 = ExitIrisLaunch.wall_uv(to_wall.basis * Vector3.UP)
	if problem == "" and not (right.is_equal_approx(Vector2(1.0, 0.0)) and up.is_equal_approx(Vector2(0.0, -1.0))):
		problem = "the picture runs %s to the pilot's right and %s upward" % [right, up]
	_done(view)
	return problem


func test_the_shader_lays_and_draws_it_by_the_same_rules() -> String:
	var code: String = ExitIrisLaunch.WALL_SHADER.code
	for part: String in ["#include \"%s\"" % SkinFaceUV.SHADER_INCLUDE, "wall_pos = VERTEX;",
			"skin_face_uv(wall_pos, vec3(0.0, 0.0, -1.0)) / skin_tile", "unshaded", "depth_test_disabled"]:
		if not code.contains(part):
			return "the shader lacks %s" % part
	return ""


func test_the_dressed_wall_fades_and_sorts_with_the_view() -> String:
	var problem: String = Skins.apply("swap", FIXTURES)
	var view: ExitIrisLaunch = _view()
	for alpha: float in [0.0, 0.4, 1.0, 0.25]:
		view.show_at(1.0, alpha)
		var dressed: ShaderMaterial = _drawn_with(view.wall) as ShaderMaterial
		if problem == "" and dressed == null:
			problem = "the wall is not dressed"
		elif problem == "" and not is_equal_approx(float(dressed.get_shader_parameter("opacity")), alpha):
			problem = "at %.2f the wall stands at opacity %s" % [alpha, dressed.get_shader_parameter("opacity")]
		elif problem == "" and dressed.render_priority != ExitIrisLaunch.RENDER_PRIORITY:
			problem = "the dressed wall is drawn at another priority than the view"
	_done(view)
	return problem


func test_a_pack_costs_no_draw_call_and_makes_nothing_while_playing() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var view: ExitIrisLaunch = _view()
	var calls: int = ExitIrisHangar.draw_calls([view])
	var problem: String = Skins.apply("swap", FIXTURES)
	view.show_at(0.0, 1.0)
	var first: Array = _pieces(view).map(_drawn_with)
	for step: int in 10:
		view.show_at(step / 10.0, 1.0)
	if problem == "" and ExitIrisHangar.draw_calls([view]) != calls:
		problem = "the view draws %d calls in a pack, %d without" % [ExitIrisHangar.draw_calls([view]), calls]
	elif problem == "" and _pieces(view).map(_drawn_with) != first:
		problem = "the view makes materials while it plays"
	elif problem == "" and (first as Array).any(func(made: Material) -> bool: return made.next_pass != null):
		problem = "the view draws a piece twice"
	_done(view)
	return problem


## Even a white picture stays darker than the rim round the opening (SKN-2).
func test_the_opening_still_reads_over_a_white_picture() -> String:
	var look: Dictionary = ExitIrisLaunchLook.load_file()
	var rim: float = (look["rim_color"] as Color).srgb_to_linear().get_luminance()
	if float(look["skin_light"]) >= rim:
		return "a white picture is drawn at %.2f, the rim at %.2f" % [look["skin_light"], rim]
	return ""


func test_the_light_must_be_in_the_file_and_in_range() -> String:
	var text: String = FileAccess.get_file_as_string(ExitIrisLaunchLook.DEFAULT_FILE)
	var values: Dictionary = JSON.parse_string(text)
	values["skin_light"] = 1.5
	if not String(ExitIrisLaunchLook.parse(JSON.stringify(values)).get("error", "")).contains("skin_light"):
		return "a skin_light of 1.5 is accepted"
	values.erase("skin_light")
	if not String(ExitIrisLaunchLook.parse(JSON.stringify(values)).get("error", "")).contains("skin_light"):
		return "a file without skin_light is accepted"
	return ""
