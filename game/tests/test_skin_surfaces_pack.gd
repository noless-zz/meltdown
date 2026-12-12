extends "res://tests/skin_surface_checks.gd"

## The skin surface slots' pack checks (#1648; SKN-3): a broken pack for any of
## the cockpit, ship and base targets is refused with the reason, an over-budget
## pack is refused, and the skinned shaders take every slot. Kept apart from
## `test_skin_surfaces.gd` to hold both under the 300-line limit (issue #2116).

## SKN-3 per new slot: an unknown texture key, a missing file and an unknown
## value key each refuse the pack with the reason, and default stays.
func test_refusals_name_the_reason_for_every_new_slot() -> String:
	var root: String = "user://skin_surface_tests"
	for target: String in NEW_TARGETS:
		var cases: Dictionary = {
			"unknown slot \"%s.sparkle\"" % target: {"slots": {"%s.sparkle" % target: ""}},
			"file \"gone.png\" is missing": {"slots": {"%s.albedo" % target: {"file": "gone.png",
					"source": "test", "generator": "none", "licence": "CC0-1.0"}}},
			"unknown key \"gloss\"": {"slots": {}, "values": {target: {"gloss": 0.1}}},
		}
		for expected: String in cases:
			var id: String = "bad_%s" % target
			DirAccess.make_dir_recursive_absolute(root.path_join(id))
			var manifest: Dictionary = {"id": id, "name": "Bad"}
			manifest.merge(cases[expected])
			var out: FileAccess = FileAccess.open(root.path_join(id).path_join(SkinPack.MANIFEST), FileAccess.WRITE)
			out.store_string(JSON.stringify(manifest))
			out.close()
			var reason: String = Skins.apply(id, root)
			var active: String = Skins.active_id()
			Skins.apply(Skins.DEFAULT_ID)
			if not reason.contains(expected):
				return "%s: refusal was \"%s\", expected it to name %s" % [target, reason, expected]
			if active != Skins.DEFAULT_ID:
				return "%s: active pack is %s after a refusal" % [target, active]
	return ""


## The budget fits the test pack's four mine wall textures exactly, so only the
## new slots' textures can push it over.
func test_an_over_budget_pack_for_a_new_slot_is_refused() -> String:
	var list: Dictionary = Skins.slot_list().duplicate()
	list["max_pack_bytes"] = SkinPack.texture_bytes(4) * 4
	var pack: Dictionary = SkinPack.load_dir(FIXTURES.path_join("swap"), list)
	if not String(pack.get("error", "")).contains("over the budget"):
		return "the test pack passed a budget of four 4x4 textures: %s" % pack.get("error", "loaded")
	return ""


## The cockpit and base room shaders parse with every skin slot's uniforms; the
## merged detail shader shares the code and never gets a texture.
func test_the_skinned_shaders_take_every_slot() -> String:
	for shader: Shader in [CockpitMaterials.shader(), HubRoomParts.SURFACE_SHADER, HubRoomParts.DETAIL_SHADER]:
		var names: Array[String] = []
		for uniform: Dictionary in shader.get_shader_uniform_list():
			names.append(str(uniform["name"]))
		for kind: String in SkinSlots.TEXTURE_KINDS:
			for wanted: String in ["skin_%s" % kind, "skin_use_%s" % kind]:
				if not names.has(wanted):
					return "%s lacks %s: %s" % [shader.resource_path, wanted, names]
		if not names.has("skin_tile"):
			return "%s lacks skin_tile" % shader.resource_path
	return ""
