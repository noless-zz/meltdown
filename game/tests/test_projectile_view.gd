extends RefCounted

## The projectiles drawn as bolts (CMB-1, MP-2, LGT-1): the view never writes
## to the projectiles, pools its bolts, places each one between ticks with the
## interpolation rule, draws a just-fired one where it is, points bolts along
## their flight and range-checks its look file.

const SCRIPT_PATHS: Array[String] = ["res://view/projectile_view.gd",
	"res://view/projectile_look.gd", "res://view/bolt_muzzles.gd", "res://view/bolt_flashes.gd",
	"res://view/projectile_weapon_looks.gd", "res://view/bolt_meshes.gd", "res://view/bolt_impacts.gd",
	"res://view/bolt_sparks.gd", "res://view/bolt_scorches.gd", "res://view/robot_bursts.gd"]
const OUTSIDE_DIRS: Array[String] = ["res://xr", "res://meta", "res://net"]
const EPSILON: float = 1e-5


func _valid_look() -> Dictionary:
	var look: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ProjectileLook.DEFAULT_FILE))
	look["emission_color"] = [1.0, 0.5, 0.1]
	return look


func _shots(count: int) -> Array[Projectile]:
	var shots: Array[Projectile] = []
	for index: int in count:
		shots.append(Projectile.new(Vector3(index, 0.0, 0.0), Vector3(0.0, 0.0, -60.0), 0, 30, 10.0))
	return shots


func _hash(projectiles: Array[Projectile]) -> int:
	var parts: Array[int] = []
	for projectile: Projectile in projectiles:
		parts.append(projectile.state_hash())
	return hash(parts)


func _bolt_ids(view: ProjectileView) -> Array[int]:
	var ids: Array[int] = []
	for index: int in view.bolt_count():
		ids.append(view.bolt(index).get_instance_id())
	return ids


func test_shown_projectiles_are_not_written() -> String:
	var view: ProjectileView = ProjectileView.new()
	var shots: Array[Projectile] = _shots(5)
	var before: int = _hash(shots)
	view.show_projectiles(shots, 0.0)
	for projectile: Projectile in shots:
		projectile.advance()
	var advanced: int = _hash(shots)
	view.show_projectiles(shots, 0.5)
	view.show_projectiles(shots, 1.0)
	var after: int = _hash(shots)
	view.free()
	if advanced == before:
		return "advancing the projectiles did not change the hash; the check is blind"
	if after != advanced:
		return "show_projectiles changed the projectiles"
	return ""


func test_bolts_are_pooled() -> String:
	var view: ProjectileView = ProjectileView.new()
	var result: String = ""
	view.show_projectiles(_shots(4), 0.5)
	var ids: Array[int] = _bolt_ids(view)
	view.show_projectiles(_shots(4), 0.5)
	if _bolt_ids(view) != ids:
		result = "bolt nodes changed while the count stayed at 4"
	view.show_projectiles(_shots(7), 0.5)
	if result == "" and (view.bolt_count() != 7 or view.get_child_count() != 7 + view.light_count() + 3):
		result = "7 shots gave %d bolts and %d children" % [view.bolt_count(), view.get_child_count()]
	var grown: Array[int] = _bolt_ids(view)
	view.show_projectiles(_shots(2), 0.5)
	if result == "" and _bolt_ids(view) != grown:
		result = "bolts were freed or replaced when the count fell"
	if result == "":
		for index: int in 7:
			if view.bolt(index).visible != (index < 2):
				result = "bolt %d visible is %s with 2 shots" % [index, view.bolt(index).visible]
	view.show_projectiles([] as Array[Projectile], 0.5)
	if result == "" and (view.bolt_count() != 7 or view.bolt(0).visible):
		result = "an empty list did not hide every bolt in the pool"
	view.free()
	return result


func test_bolts_are_interpolated_between_ticks() -> String:
	var view: ProjectileView = ProjectileView.new()
	var shot: Projectile = Projectile.new(Vector3(1.0, 2.0, 3.0), Vector3(6.0, 0.0, -60.0), 0, 30, 1.0)
	var shots: Array[Projectile] = [shot]
	view.show_projectiles(shots, 0.0)
	shot.advance()
	var result: String = ""
	for alpha: float in [0.0, 0.25, 0.5, 1.0]:
		view.show_projectiles(shots, alpha)
		var expected: Vector3 = shot.position + shot.velocity * ShipState.TICK_DT * (alpha - 1.0)
		if not view.bolt(0).position.is_equal_approx(expected):
			result = "alpha %s drew %s, expected %s" % [alpha, view.bolt(0).position, expected]
			break
	view.show_projectiles(shots, 2.0)
	if result == "" and not view.bolt(0).position.is_equal_approx(shot.position):
		result = "alpha above 1 was not clamped: drew %s" % view.bolt(0).position
	view.free()
	return result


func test_a_projectile_fired_this_tick_is_drawn_where_it_is() -> String:
	var view: ProjectileView = ProjectileView.new()
	var old: Projectile = Projectile.new(Vector3.ZERO, Vector3(0.0, 0.0, -60.0), 0, 30, 1.0)
	var shots: Array[Projectile] = [old]
	view.show_projectiles(shots, 0.0)
	old.advance()
	var fired: Projectile = Projectile.new(Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, -60.0), 0, 30, 1.0)
	shots.append(fired)
	var result: String = ""
	# Several frames can fall within one tick; none may draw it behind the muzzle.
	for alpha: float in [0.2, 0.6]:
		view.show_projectiles(shots, alpha)
		if not view.bolt(1).position.is_equal_approx(fired.position):
			result = "fired this tick, alpha %s drew %s, not %s" % [alpha, view.bolt(1).position, fired.position]
			break
	if result == "" and view.bolt(0).position.is_equal_approx(old.position):
		result = "the older projectile was not interpolated"
	old.advance()
	fired.advance()
	view.show_projectiles(shots, 0.5)
	var expected: Vector3 = fired.position + fired.velocity * ShipState.TICK_DT * -0.5
	if result == "" and not view.bolt(1).position.is_equal_approx(expected):
		result = "on its next tick it drew %s, expected %s" % [view.bolt(1).position, expected]
	view.free()
	return result


func test_bolts_point_along_their_velocity() -> String:
	var directions: Array[Vector3] = [
		Vector3.FORWARD, Vector3.UP, Vector3.DOWN, Vector3(1.0, 2.0, -3.0), Vector3(0.0, 0.01, 5.0),
	]
	for direction: Vector3 in directions:
		var basis: Basis = ProjectileView.bolt_basis(direction * 40.0)
		if not basis.y.is_equal_approx(direction.normalized()):
			return "bolt axis %s for velocity %s" % [basis.y, direction]
		if not is_equal_approx(basis.determinant(), 1.0) or not basis.is_conformal():
			return "basis for %s is not a pure rotation: %s" % [direction, basis]
	if ProjectileView.bolt_basis(Vector3.ZERO) != Basis.IDENTITY:
		return "a projectile at rest did not get the identity"
	var view: ProjectileView = ProjectileView.new()
	var shots: Array[Projectile] = [Projectile.new(Vector3.ZERO, Vector3(3.0, 0.0, 4.0), 0, 30, 1.0)]
	view.show_projectiles(shots, 1.0)
	var axis: Vector3 = view.bolt(0).basis.y
	view.free()
	if not axis.is_equal_approx(Vector3(0.6, 0.0, 0.8)):
		return "the shown bolt points along %s" % axis
	return ""


func test_look_file_loads_and_shapes_the_bolts() -> String:
	var view: ProjectileView = ProjectileView.new()
	var result: String = view.look_error
	var bolt_mesh: CylinderMesh = null
	if result == "":
		view.show_projectiles(_shots(1), 1.0)
		bolt_mesh = view.bolt(0).mesh as CylinderMesh
	if result == "" and bolt_mesh == null:
		result = "a bolt has no cylinder mesh"
	if result == "" and (not is_equal_approx(bolt_mesh.height, view.bolt_length_m)
			or not is_equal_approx(bolt_mesh.top_radius, view.bolt_radius_m)):
		result = "the mesh does not follow the look file"
	if result == "":
		# The core's material takes a skin pack's pattern as brightness only (#1986).
		var material: ShaderMaterial = bolt_mesh.material as ShaderMaterial
		if material == null or material.shader != ShotSkin.SHADER \
				or ShotSkin.color_of(material) != view.emission_color:
			result = "the bolt material is not the unshaded shot core in the look's colour"
	if result == "" and view.bolt(0).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		result = "bolts cast shadows"
	view.free()
	return result


func test_bad_look_values_are_rejected_with_the_field_named() -> String:
	for key: String in ProjectileLook.KEYS:
		if ProjectileLook.NAME_KEYS.has(key):
			continue  # Names are checked in test_projectile_weapon_looks.gd.
		var is_color: bool = ProjectileLook.COLOR_KEYS.has(key)
		var high: Dictionary = _valid_look()
		high[key] = [2.0, 0.5, 0.5] if is_color else float(ProjectileLook.RANGES[key][1]) + 1.0
		var low: Dictionary = _valid_look()
		low[key] = [0.5, -0.1, 0.5] if is_color else float(ProjectileLook.RANGES[key][0]) - 0.001
		var wrong_type: Dictionary = _valid_look()
		wrong_type[key] = true
		for bad: Dictionary in [high, low, wrong_type]:
			var error: Variant = ProjectileView.parse_look(JSON.stringify(bad)).get("error", "")
			if error == "" or not key in str(error):
				return "%s gave error \"%s\"" % [JSON.stringify(bad), error]
	var short_color: Dictionary = _valid_look()
	short_color["emission_color"] = [1.0, 0.5]
	var short_impact: Dictionary = _valid_look()
	short_impact["impact_color"] = [1.0, 0.5]
	var unknown: Dictionary = _valid_look()
	unknown["glow"] = 1.0
	for bad: Dictionary in [short_color, short_impact, unknown]:
		if not ProjectileView.parse_look(JSON.stringify(bad)).has("error"):
			return "%s was accepted" % JSON.stringify(bad)
	if ProjectileView.parse_look(JSON.stringify(_valid_look())).has("error"):
		return "valid data was rejected"
	return ""


func test_a_rejected_or_missing_look_falls_back_to_defaults() -> String:
	var view: ProjectileView = ProjectileView.new()
	var result: String = ""
	view.bolt_length_m = 3.0
	var error: String = view.load_look("res://view/no_such_look.json")
	if error == "" or view.look_error != error:
		result = "a missing file gave no error"
	elif view.bolt_length_m != ProjectileLook.DEFAULTS["bolt_length_m"] \
			or view.bolt_radius_m != ProjectileLook.DEFAULTS["bolt_radius_m"] \
			or view.emission_color != ProjectileLook.DEFAULTS["emission_color"] \
			or view.muzzles.forward_m != ProjectileLook.DEFAULTS["muzzle_forward_m"] \
			or view.impact_flashes.radius_m != ProjectileLook.DEFAULTS["impact_flash_radius_m"]:
		result = "a missing file did not restore the default look"
	if result == "" and view.load_look() != "":
		result = "the shipped look file was rejected: %s" % view.look_error
	view.free()
	return result


## The defaults in code and the shipped file are the same look for the keys
## the file had before #1309, so a missing file on a device keeps the bolts of
## before; the effects added since are off in the defaults (today's look).
func test_defaults_match_the_shipped_file() -> String:
	var values: Dictionary = ProjectileView.parse_look(
		FileAccess.get_file_as_string(ProjectileView.DEFAULT_LOOK_FILE))
	if values.has("error"):
		return str(values["error"])
	for key: String in ProjectileLook.FIRST_KEYS:
		var shipped: Variant = values[key]
		var default: Variant = ProjectileLook.DEFAULTS[key]
		var same: bool = (shipped as Color).is_equal_approx(default) if shipped is Color \
			else is_equal_approx(float(shipped), float(default))
		if not same or typeof(shipped) != typeof(default):
			return "shipped %s is %s, the default %s" % [key, shipped, default]
	return ""


## `view/` may read `core/` and nothing in `xr/`, `meta/` or `net/`.
func test_reads_no_layer_above_core() -> String:
	var found_any: bool = false
	for root: String in OUTSIDE_DIRS:
		for file: String in DirAccess.get_files_at(root):
			if not file.ends_with(".gd"):
				continue
			var found: RegExMatch = RegEx.create_from_string("class_name\\s+(\\w+)") \
				.search(FileAccess.get_file_as_string(root.path_join(file)))
			if found == null:
				continue
			found_any = true
			var name_pattern: RegEx = RegEx.create_from_string("\\b%s\\b" % found.get_string(1))
			for path: String in SCRIPT_PATHS:
				if name_pattern.search(FileAccess.get_file_as_string(path)) != null:
					return "%s references %s from %s" % [path, found.get_string(1), root]
	if not found_any:
		return "no classes were read from %s" % [OUTSIDE_DIRS]
	return ""
