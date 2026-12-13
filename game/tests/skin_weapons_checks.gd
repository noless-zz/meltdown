extends RefCounted

## Shared constants and helpers for `test_skin_weapons.gd`: the dropped guns and
## shots drawn, their pieces and materials read, and a test pack written. They
## live in a base script so the test file stays under the 300-line limit (issue
## #2190) without splitting its cases; the test file extends this one, so every
## name still answers through it, also for `test_skin_weapons_pack.gd` and
## `test_hub_ship_mounts_skin.gd`, which preload the test file.

const ObjectUVTest := preload("res://tests/test_skin_object_uv.gd")
const ROOT: String = "user://skin_tests_weapons"
const SHOT_SHADER: String = "res://view/skin_shot.gdshader"
const PX: int = 16
const GUN: String = "pulse_cannon"
const SHOTS: Array[String] = ["pulse_cannon", "needle_gun", "slug_thrower", "arc_lance"]


## A salvage view drawing two dropped pulse cannons and a needle gun.
func _drops() -> SalvageView:
	var view: SalvageView = SalvageView.new()
	var items: Array[SalvageItem] = [SalvageItem.new(GUN, Vector3.ZERO),
			SalvageItem.new(GUN, Vector3(3.0, 0.0, 0.0)), SalvageItem.new("needle_gun", Vector3(6.0, 0.0, 0.0))]
	view.show_salvage(items, items, 1.0)
	return view


## The pieces of the gun drawn by pooled node `index`, split into its body
## pieces and its glowing ones.
func _pieces(view: SalvageView, index: int) -> Dictionary:
	var found: Dictionary = {"body": [], "glow": []}
	for piece: Node in PickupModel.model_of(view.node(index)).get_children():
		var part: MeshInstance3D = piece as MeshInstance3D
		(found["body" if part.material_override is ShaderMaterial else "glow"] as Array).append(part)
	return found


## Each weapon's shot core material, from a projectile view of the shipped look.
func _cores(bolts: ProjectileView) -> Dictionary:
	var cores: Dictionary = {}
	for id: String in SHOTS:
		cores[id] = bolts.meshes.head(id).material
	return cores


## Writes pack `id` into `ROOT` with every `weapons` slot filled by `colour`
## (or the test picture), and `extra` merged into the manifest.
func _write_pack(id: String, colour: Variant, extra: Dictionary = {}) -> String:
	var dir: String = ROOT.path_join(id)
	DirAccess.make_dir_recursive_absolute(dir)
	var picture: Image = SkinTestImage.image(PX * 4) if colour == null else Image.create_empty(PX, PX, false, Image.FORMAT_RGBA8)
	if colour != null:
		picture.fill(colour)
	var slots: Dictionary = {}
	for kind: String in SkinSlots.TEXTURE_KINDS:
		var file: String = "weapons.%s.png" % kind
		picture.save_png(dir.path_join(file))
		slots["weapons.%s" % kind] = {"file": file, "source": "test", "generator": "none", "licence": "CC0-1.0"}
	var manifest: Dictionary = {"id": id, "name": id, "slots": slots}
	manifest.merge(extra, true)
	var out: FileAccess = FileAccess.open(dir.path_join(SkinPack.MANIFEST), FileAccess.WRITE)
	out.store_string(JSON.stringify(manifest))
	out.close()
	return dir


## Everything the pack may not touch: each gun's glow pieces and body values,
## and each shot's core colour, trail, muzzle flash and sparks.
func _tells(view: SalvageView, bolts: ProjectileView) -> Dictionary:
	var shown: Dictionary = {}
	for index: int in 3:
		var pieces: Dictionary = _pieces(view, index)
		for glow: MeshInstance3D in pieces["glow"]:
			var material: StandardMaterial3D = glow.material_override as StandardMaterial3D
			shown["glow %d %s" % [index, glow.get_index()]] = [material.albedo_color, material.emission,
					material.emission_energy_multiplier, material.albedo_texture, material.emission_texture]
		shown["body %d" % index] = WeaponSkin.values_of((pieces["body"][0] as MeshInstance3D).material_override as ShaderMaterial)
	for id: String in SHOTS:
		var look: Dictionary = bolts.meshes.look(id)
		var trail: StandardMaterial3D = bolts.meshes.trail(id).material as StandardMaterial3D
		shown["shot %s" % id] = [ShotSkin.color_of(bolts.meshes.head(id).material as ShaderMaterial),
				trail.albedo_color, trail.emission, trail.albedo_texture, look["muzzle_flash_radius_m"],
				look["spark_color"], look["trail_length_m"]]
	shown["flash"] = [bolts.muzzle_flashes.material().emission, bolts.muzzle_flashes.material().albedo_texture]
	return shown
