extends RefCounted

## The guns fitted on the cradle ship are the guns dropped in the mine (#2565,
## CRF-4, GFX-2, SKN-1): a fitted primary and a fitted secondary are drawn
## with the dropped gun's model for that weapon (`PickupModel`, as
## `SalvageView` hangs it), at the mount's point, the muzzle to the nose, at
## the kind's `model_m`, the body in the `weapons` skin target; unfitting
## shows the mark again; a weapon with no dropped model keeps the plain piece;
## and fitting the guns makes no mesh or material in that frame (PRF-4).

const WeaponsTest := preload("res://tests/test_skin_weapons.gd")
const PRIMARY: String = "pulse_cannon"
const SECONDARY: String = "wisp_seeker"
## A gun `salvage_look.json` gives no model.
const PLAIN_GUN: String = "drift_mortar"
const PACK: String = "hub_ship_guns"
## Not the default layer, so a part left on it shows.
const LAYERS: int = 4


static func _mounts() -> HubShipMounts:
	return HubShipMounts.new(ShipLook.load_file(), Color.WHITE, LAYERS)


## A drawing with primary[0] and secondary[0] holding `primary` and
## `secondary` ("" leaves that slot empty), marked as at the bay.
static func _drawing(primary: String, secondary: String) -> Dictionary:
	var mounts: Array[Dictionary] = []
	for slot: Array in [["primary", primary], ["secondary", secondary]]:
		mounts.append({"slot": "%s[0]" % slot[0], "kind": slot[0], "index": 0, "selected": false,
				"filled": slot[1] != "", "item": slot[1]})
	return {"pointable": true, "marked": true, "mounts": mounts}


## The dropped model of `item`, as `SalvageView` reads it.
static func _dropped(item: String) -> Dictionary:
	var looks: Dictionary = SalvageView.parse_look(FileAccess.get_file_as_string(SalvageView.DEFAULT_LOOK_FILE))
	return looks["parts"].get(item, {}).get(SalvageView.MODEL_KEY, {})


## Whether `piece` carries `item`'s dropped model at `kind`'s mount: one part
## per model piece, each at the model's own place and shape, glow pieces
## glowing and body pieces in a `WeaponSkin` body, the holder at the mount's
## point scaled to `model_m` and unturned. "" when it does.
static func _drawn_as_dropped(mounts: HubShipMounts, kind: String, item: String) -> String:
	var piece: MeshInstance3D = mounts.pieces["%s[0]" % kind]
	var model: Dictionary = _dropped(item)
	var built: Node3D = PickupModel.model_of(piece)
	if model.is_empty():
		return "%s has no dropped model in the shipped look" % item
	if built == null or built.get_child_count() != (model["pieces"] as Array).size():
		return "the %s mount does not carry %s's %d-piece dropped model" % [kind, item, (model["pieces"] as Array).size()]
	if piece.mesh != null:
		return "the %s mount still draws its plain piece under the model" % kind
	var size_m: float = float(mounts._mounts["kinds"][kind][ShipLookMounts.MODEL_M])
	var at: Vector3 = ShipLookMounts.point(mounts._mounts, kind, 0) + mounts._mounts["kinds"][kind][ShipLookMounts.MODEL_AT]
	var want: Transform3D = Transform3D(Basis.from_scale(Vector3.ONE * size_m), at)
	if size_m <= 0.0 or not piece.transform.is_equal_approx(want):
		return "the %s model stands at %s, want the mount's point (moved by model_at_m) at %.2f m, muzzle to the nose" % [kind, piece.transform, size_m]
	for index: int in built.get_child_count():
		var part: MeshInstance3D = built.get_child(index) as MeshInstance3D
		var spec: Dictionary = model["pieces"][index]
		var turn: Vector3 = spec["turn"] * (PI / 180.0)
		var place: Transform3D = Transform3D(Basis.from_euler(turn) * Basis.from_scale(spec["size"]), spec["offset"])
		if part.layers != piece.layers:
			return "%s piece %d is on layers %d, the mount's on %d: the room's camera would not draw it" % [item, index,
					part.layers, piece.layers]
		if not part.transform.is_equal_approx(place):
			return "%s piece %d sits at %s, the dropped gun's at %s" % [item, index, part.transform, place]
		if part.mesh.get_class() != RobotMeshes.build_mesh(spec["shape"]).get_class():
			return "%s piece %d is a %s, the dropped gun's a %s" % [item, index, part.mesh.get_class(), spec["shape"]]
		var body: bool = part.material_override is ShaderMaterial \
				and (part.material_override as ShaderMaterial).shader == WeaponSkin.SHADER
		if bool(spec["glow"]) == body:
			return "%s piece %d draws with %s" % [item, index, part.material_override]
		if spec["glow"] and not (part.material_override as StandardMaterial3D).emission_enabled:
			return "%s's core does not glow on the ship" % item
	return ""


func test_a_fitted_primary_and_secondary_are_the_dropped_guns_at_their_mounts() -> String:
	var mounts: HubShipMounts = _mounts()
	mounts.show_mounts(_drawing(PRIMARY, SECONDARY))
	var problem: String = _drawn_as_dropped(mounts, "primary", PRIMARY)
	if problem == "":
		problem = _drawn_as_dropped(mounts, "secondary", SECONDARY)
	if problem == "" and not mounts.pieces["primary[0]"].visible:
		problem = "the fitted primary is hidden"
	mounts.free()
	return problem


func test_unfitting_a_gun_shows_its_mark_again_and_another_gun_swaps_the_model() -> String:
	var mounts: HubShipMounts = _mounts()
	mounts.show_mounts(_drawing(PRIMARY, SECONDARY))
	mounts.show_mounts(_drawing("", SECONDARY))
	var problem: String = ""
	if mounts.pieces["primary[0]"].visible:
		problem = "the unfitted primary's gun is still drawn"
	elif not mounts.marks["primary[0]"].visible:
		problem = "the unfitted primary's mark is not shown"
	mounts.show_mounts(_drawing(SECONDARY, SECONDARY))
	if problem == "":
		problem = _drawn_as_dropped(mounts, "primary", SECONDARY)
	mounts.free()
	return problem


func test_a_gun_with_no_dropped_model_keeps_the_plain_piece() -> String:
	var mounts: HubShipMounts = _mounts()
	mounts.show_mounts(_drawing(PRIMARY, ""))
	mounts.show_mounts(_drawing(PLAIN_GUN, ""))
	var piece: MeshInstance3D = mounts.pieces["primary[0]"]
	var problem: String = ""
	if not _dropped(PLAIN_GUN).is_empty():
		problem = "%s now has a dropped model; pick a gun without one" % PLAIN_GUN
	elif PickupModel.model_of(piece) != null:
		problem = "%s is drawn with another gun's model" % PLAIN_GUN
	elif piece.mesh == null or not (piece.material_override is ShaderMaterial):
		problem = "%s has no plain gun piece" % PLAIN_GUN
	mounts.free()
	return problem


## The pack's `weapons` image reaches the fitted gun's model and is gone again
## back on `default`.
func test_the_fitted_guns_model_wears_the_weapons_skin_target() -> String:
	var writer: WeaponsTest = WeaponsTest.new()
	writer._write_pack(PACK, null)
	var mounts: HubShipMounts = _mounts()
	mounts.show_mounts(_drawing(PRIMARY, SECONDARY))
	var body: ShaderMaterial = null
	for part: Node in PickupModel.model_of(mounts.pieces["primary[0]"]).get_children():
		if (part as MeshInstance3D).material_override is ShaderMaterial:
			body = (part as MeshInstance3D).material_override
	var problem: String = Skins.apply(PACK, WeaponsTest.ROOT)
	if problem == "" and body == null:
		problem = "the fitted gun's model has no body"
	elif problem == "" and (not bool(body.get_shader_parameter("skin_use_albedo"))
			or body.get_shader_parameter("skin_albedo") != Skins.texture("weapons.albedo")):
		problem = "under %s the fitted gun's model does not read the weapons image" % PACK
	Skins.apply(Skins.DEFAULT_ID)
	if problem == "" and bool(body.get_shader_parameter("skin_use_albedo")):
		problem = "back on default the fitted gun's model still reads the pack"
	mounts.free()
	return problem


## Every dropped gun's meshes and materials are made with the mounts, so
## fitting guns, and swapping one for another, makes none (PRF-4).
func test_fitting_and_swapping_dropped_guns_makes_no_mesh_or_material() -> String:
	var root: Node3D = Node3D.new()
	var mounts: HubShipMounts = _mounts()
	root.add_child(mounts)
	var before: Dictionary = HubCensus.take(root)
	mounts.show_mounts(_drawing(PRIMARY, SECONDARY))
	mounts.show_mounts(_drawing(SECONDARY, PRIMARY))
	var made: Dictionary[String, int] = HubCensus.made(before, HubCensus.take(root))
	var problem: String = ""
	for kind: String in [HubCensus.MESHES, HubCensus.MATERIALS]:
		if problem == "" and made[kind] != 0:
			problem = "fitting dropped guns made %d %s" % [made[kind], kind]
	root.free()
	return problem


func test_bad_model_fields_are_named() -> String:
	var cases: Dictionary = {
		"\"mounts.kinds.primary.model_m\"": func(kind: Dictionary) -> void: kind["model_m"] = 3.0,
		"\"mounts.kinds.primary.model_at_m\"": func(kind: Dictionary) -> void: kind["model_at_m"] = [0.0, 0.0],
	}
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ShipLook.PATH))
	for want: String in cases:
		var copy: Dictionary = raw.duplicate(true)
		(cases[want] as Callable).call(copy[ShipLook.MOUNTS]["kinds"]["primary"])
		var parsed: Dictionary = ShipLook.parse(copy)
		if not str(parsed.get("error", "")).contains(want):
			return "a bad gun model field gave %s, want an error naming %s" % [parsed.get("error", "no error"), want]
	return ""
