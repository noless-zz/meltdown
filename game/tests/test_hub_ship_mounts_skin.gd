extends RefCounted

## The guns fitted on the cradle ship take the `weapons` skin target (#2012,
## rest of #1986; SKN-1, SKN-2, SKN-6, PRF-4, CRF-4): each fitted primary and
## secondary wears its kind's one `WeaponSkin` body material, in the values of
## the look's material for that kind, so under `default` it draws as the hull's
## trim did; utility pieces keep the hull's material; fitting guns makes no
## material; a pack dresses the guns and not the hull's trim; and the test
## picture reads the right way on both sides of every fitted gun. Every test
## that applies a pack puts `default` back.

const WeaponsTest := preload("res://tests/test_skin_weapons.gd")
const ObjectUVTest := preload("res://tests/test_skin_object_uv.gd")
const PACK: String = "hub_guns"
const GUN_SLOTS: Array[String] = ["primary[0]", "primary[1]", "secondary[0]", "secondary[1]"]


## Mounts on the shipped ship look, not yet showing anything.
static func _mounts() -> HubShipMounts:
	return HubShipMounts.new(ShipLook.load_file(), Color.WHITE, 1)


## A drawing with every weapon slot filled, and the first utility slot too
## unless `guns_only`.
static func _all_fitted(guns_only: bool = false) -> Dictionary:
	var mounts: Array[Dictionary] = []
	for kind: String in ["primary", "secondary", ShipLookMounts.UTILITY]:  # Not the part slots (#2532).
		var count: int = ShipLookMounts.count_of(kind)
		if kind == ShipLookMounts.UTILITY:
			count = 0 if guns_only else 1
		for index: int in count:
			mounts.append({"slot": "%s[%d]" % [kind, index], "kind": kind, "index": index, "selected": false,
					"filled": true})
	return {"pointable": false, "marked": false, "mounts": mounts}


static func _kind_of(slot: String) -> String:
	return slot.substr(0, slot.find("["))


func test_fitted_guns_share_one_weapon_body_per_kind_in_the_looks_values() -> String:
	Skins.apply(Skins.DEFAULT_ID)
	var mounts: HubShipMounts = _mounts()
	mounts.show_mounts(_all_fitted())
	var problem: String = ""
	for slot: String in GUN_SLOTS:
		var kind: String = _kind_of(slot)
		var drawn: Material = mounts.pieces[slot].material_override
		var shared: Material = mounts.pieces["%s[0]" % kind].material_override
		var own: StandardMaterial3D = mounts._look.material(mounts._mounts["kinds"][kind]["material"])
		var want: Dictionary = {"albedo": own.albedo_color, "roughness": own.roughness, "metallic": own.metallic}
		if problem == "" and not (drawn is ShaderMaterial and (drawn as ShaderMaterial).shader == WeaponSkin.SHADER):
			problem = "%s's fitted piece draws with %s, not a gun body" % [slot, drawn]
		elif problem == "" and drawn != shared:
			problem = "the two %s pieces draw with two materials" % kind
		elif problem == "" and str(WeaponSkin.values_of(drawn as ShaderMaterial)) != str(want):
			problem = "%s draws %s, the look's %s is %s" % [slot, WeaponSkin.values_of(drawn as ShaderMaterial),
					mounts._mounts["kinds"][kind]["material"], want]
	if problem == "" and mounts.pieces["primary[0]"].material_override == mounts.pieces["secondary[0]"].material_override:
		problem = "primaries and secondaries share one material; each kind has its own look"
	var utility: Material = mounts.pieces["utility[0]"].material_override
	if problem == "" and utility != mounts._look.material(mounts._mounts["kinds"]["utility"]["material"]):
		problem = "a fitted utility draws with %s, not the hull's material" % utility
	mounts.free()
	return problem


## The guns' materials are made with the mounts and counted there, so fitting
## every gun adds pieces but no material (PRF-4). (A utility piece wears the
## hull's material, which the ship itself already draws with.)
func test_fitting_guns_makes_no_material() -> String:
	var root: Node3D = Node3D.new()
	var mounts: HubShipMounts = _mounts()
	root.add_child(mounts)
	var before: Dictionary = HubCensus.take(root)
	mounts.show_mounts(_all_fitted(true))
	var made: Dictionary[String, int] = HubCensus.made(before, HubCensus.take(root))
	var problem: String = ""
	if made[HubCensus.MATERIALS] != 0:
		problem = "fitting every gun made %d materials" % made[HubCensus.MATERIALS]
	elif mounts.kept_materials().size() != 4 + mounts._models.kept_materials().size():
		problem = "the mounts keep %d materials, want two marks, two gun bodies and the dropped guns' (#2565)" \
				% mounts.kept_materials().size()
	root.free()
	return problem


## A pack's `weapons` images reach the fitted guns and nothing reaches the
## hull's trim; back on `default` the guns read no image again.
func test_a_pack_dresses_the_fitted_guns_and_not_the_trim() -> String:
	var writer: WeaponsTest = WeaponsTest.new()
	writer._write_pack(PACK, null)
	var mounts: HubShipMounts = _mounts()
	mounts.show_mounts(_all_fitted())
	var problem: String = Skins.apply(PACK, WeaponsTest.ROOT)
	var gun: ShaderMaterial = mounts.pieces["primary[0]"].material_override as ShaderMaterial
	var trim: StandardMaterial3D = mounts._look.material("trim")
	if problem == "" and (not bool(gun.get_shader_parameter("skin_use_albedo"))
			or gun.get_shader_parameter("skin_albedo") != Skins.texture("weapons.albedo")):
		problem = "under %s the fitted primary does not read the weapons image" % PACK
	if problem == "" and trim.albedo_texture != null:
		problem = "under %s the hull's trim reads a texture" % PACK
	Skins.apply(Skins.DEFAULT_ID)
	if problem == "" and bool(gun.get_shader_parameter("skin_use_albedo")):
		problem = "back on default the fitted primary still reads the pack"
	mounts.free()
	return problem


## The test picture as a viewer at each side of every fitted gun sees it, laid
## in the gun's own space (the mount's point, the ship's axes): the arrow up
## and the F unmirrored on the left, the right and the top; from the gun's
## left the picture runs muzzle (the nose, -Z) to breech, from its right
## breech to muzzle (SKN-6).
func test_the_test_picture_reads_right_on_both_sides_of_every_fitted_gun() -> String:
	var mounts: HubShipMounts = _mounts()
	mounts.show_mounts(_all_fitted())
	var checker: ObjectUVTest = ObjectUVTest.new()
	var tile: float = float(Skins.slot_list()["targets"][Skins.WEAPONS_TARGET]["tile_m"])
	var picture: Image = SkinTestImage.image()
	var sides: Dictionary = {"left": Vector3.LEFT, "right": Vector3.RIGHT, "top": Vector3.UP}
	var problem: String = ""
	for slot: String in GUN_SLOTS:
		var part: MeshInstance3D = mounts.pieces[slot]
		var rest: Transform3D = WeaponSkin.rest_of(part)
		if problem == "" and not rest.is_equal_approx(Transform3D(part.transform.basis, Vector3.ZERO)):
			problem = "%s is laid at %s, not at its mount in the ship's axes" % [slot, rest]
		var arrays: Array = (part.mesh as PrimitiveMesh).get_mesh_arrays()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for what: String in sides:
			if problem != "":
				break
			var facing: Vector3 = sides[what]
			var best: Dictionary = {}
			for index: int in normals.size():
				var normal: Vector3 = (rest.basis.inverse().transposed() * normals[index]).normalized()
				if best.is_empty() or normal.dot(facing) > float(best["dot"]):
					best = {"dot": normal.dot(facing), "normal": normal, "at": rest * points[index]}
			if float(best["dot"]) < 0.99:
				problem = "%s: no face of the gun faces %s" % [slot, what]
			if problem == "":
				problem = checker._seen_reads_right(picture, best["at"], best["normal"], checker._viewer(facing), tile,
						"%s %s" % [slot, what])
			if problem == "" and what != "top":
				var here: float = SkinObjectUV.uv(best["at"], best["normal"]).x
				var breechward: float = SkinObjectUV.uv(best["at"] - WeaponSkin.MUZZLE * 0.01, best["normal"]).x
				if (breechward > here) != (what == "left"):
					problem = "%s %s: the picture's left-to-right runs %s the muzzle" % [slot, what,
							"from" if breechward > here else "to"]
	mounts.free()
	return problem
