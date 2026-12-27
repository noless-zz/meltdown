extends RefCounted

## The pilot's own hands throw no shadow on the mine (#3153, GFX-4, PLT-5): the
## generic shape, the labels however often they are rebuilt, and a runtime or
## Meta model that arrives after the shape was built; then everything under the
## rig in the main scene, on all four presets. The mine keeps its shadows.

const RIG_SCENE: String = "res://xr/xr_rig.tscn"
const PRESETS: Array[int] = [1, 2, 3, 4]
const FRAME: float = 1.0 / 90.0


func _main() -> Node:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	return main


## "" when nothing under `root` casts a shadow, else the casters' paths below it.
static func _none(root: Node, what: String) -> String:
	var names: PackedStringArray = PackedStringArray()
	for node: GeometryInstance3D in HandLayer.casters(root):
		names.append(str(root.get_path_to(node)))
	return "" if names.is_empty() else "%s: these cast a shadow: %s" % [what, ", ".join(names)]


func test_the_shape_and_its_labels_cast_none_also_after_a_relabel() -> String:
	var rig: Node = (load(RIG_SCENE) as PackedScene).instantiate()
	rig.call("build")
	var problem: String = ""
	for hand: String in ["left", "right"]:
		var model: ControllerModel = rig.call("model_for", hand) as ControllerModel
		if model.label_texts().is_empty():
			problem = "the %s controller has no labels to look at" % hand
		if problem == "":
			problem = _none(model, "the %s controller" % hand)
	rig.set("pickup_hint", true)  # Builds the labels anew.
	if problem == "":
		problem = _none(rig, "the rig after a relabel")
	rig.free()
	return problem


func test_a_runtime_model_arriving_later_casts_none() -> String:
	var model: ControllerModel = ControllerModel.new("right")
	model.build()
	var arrived: Node3D = Node3D.new()
	var mesh: MeshInstance3D = MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	arrived.add_child(mesh)
	model.runtime_models().add_child(arrived)
	model.runtime_models().render_model_added.emit(arrived)
	var problem: String = _none(model, "the runtime's model")
	# A mesh the runtime adds only after its signal is caught by the deferred call.
	var late: MeshInstance3D = MeshInstance3D.new()
	arrived.add_child(late, false, Node.INTERNAL_MODE_BACK)
	model.tag_hands()
	if problem == "":
		problem = _none(model, "a mesh added after the signal")
	model.free()
	return problem


func test_a_meta_model_arriving_later_casts_none() -> String:
	var model: ControllerModel = ControllerModel.new("left")
	model.build()
	var vendor: Node3D = Node3D.new()
	vendor.name = ControllerModel.VENDOR_MODEL_NAME
	vendor.add_child(MeshInstance3D.new())
	model.add_child(vendor)
	model.on_vendor_model_loaded()
	var problem: String = _none(model, "the Meta model")
	model.free()
	return problem


func test_nothing_under_the_rig_casts_on_any_preset_and_the_mine_still_does() -> String:
	var main: Node = _main()
	var rig: Node = main.get_node("XRRig")
	var problem: String = ""
	for number: int in PRESETS:
		(main.get("comfort") as ComfortWiring).set_preset(number)
		for i: int in 5:
			main.call("apply_controls", ControllerSampler.idle_values())
			main.call("advance_frame", FRAME)
		problem = _none(rig, "preset %d" % number)
		if problem == "" and (main.get("comfort") as ComfortWiring).number != number:
			problem = "preset %d was not taken" % number
		if problem != "":
			break
	if problem == "" and HandLayer.casters(main).is_empty():
		problem = "nothing outside the rig casts a shadow either"
	main.free()
	return problem


func test_only_the_given_root_is_changed() -> String:
	var parent: Node3D = Node3D.new()
	var hand: MeshInstance3D = MeshInstance3D.new()
	var rock: MeshInstance3D = MeshInstance3D.new()
	parent.add_child(hand)
	parent.add_child(rock)
	var first: int = HandLayer.no_shadow(hand)
	var second: int = HandLayer.no_shadow(hand)
	var left: Array[GeometryInstance3D] = HandLayer.casters(parent)
	var right: bool = first == 1 and second == 0 and left.size() == 1 and left[0] == rock
	parent.free()
	return "" if right and HandLayer.no_shadow(null) == 0 else "changed %d, then %d; %d casters left" % [first, second, left.size()]
