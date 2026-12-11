extends RefCounted

## Keeps `view/projectile_view.gd` and `view/debris_view.gd` under 260 lines
## (#2113), since both gain a case with each new weapon, shot look or debris
## kind (M4b, M7), and checks that the names moved to `ProjectileViewPool` and
## `DebrisViewEntries` are still reached through the original classes. A file
## of its own so the existing view tests keep their tests as they were.

const MAX_LINES: int = 260
const PATHS: Array[String] = ["res://view/projectile_view.gd", "res://view/debris_view.gd"]


func test_view_files_stay_under_260_lines() -> String:
	for path: String in PATHS:
		var text: String = FileAccess.get_file_as_string(path)
		if text == "":
			return "could not read %s" % path
		var lines: int = text.split("\n").size()
		if text.ends_with("\n"):
			lines -= 1
		if lines > MAX_LINES:
			return "%s is %d lines, over %d" % [path, lines, MAX_LINES]
	return ""


func test_projectile_view_still_answers_for_its_pool() -> String:
	var view: ProjectileView = ProjectileView.new()
	var failure: String = _check_projectile_view(view)
	view.free()
	return failure


func test_debris_view_still_answers_for_its_entries() -> String:
	var view: DebrisView = DebrisView.new()
	var failure: String = _check_debris_view(view)
	view.free()
	return failure


func _check_projectile_view(view: ProjectileView) -> String:
	if not (view is ProjectileViewPool):
		return "ProjectileView no longer extends ProjectileViewPool"
	if ProjectileView.NODE_NAME != "ProjectileView" or view.name != ProjectileView.NODE_NAME:
		return "NODE_NAME is not reached through ProjectileView"
	if ProjectileView.LIGHT_PREFIX != BoltLights.LIGHT_PREFIX \
			or ProjectileView.SHIP_HIT_RADIUS_M != BoltImpacts.SHIP_HIT_RADIUS_M \
			or ProjectileView.DEFAULT_LOOK_FILE != ProjectileLook.DEFAULT_FILE:
		return "ProjectileView's forwarded constants no longer match their owners"
	if view.look_error != "":
		return "the shipped projectile look was rejected: %s" % view.look_error
	if ProjectileView.parse_look("{}").is_empty():
		return "parse_look is not reached through ProjectileView"
	if view.weapon_rows().is_empty():
		return "weapon_rows is not reached through ProjectileView"
	if ProjectileView.bolt_basis(Vector3.ZERO) != Basis.IDENTITY:
		return "bolt_basis is not reached through ProjectileView"
	var ships: Array[ShipState] = []
	var robots: Array[RobotState] = []
	view.set_scene(ships, robots, null)
	var projectile: Projectile = Projectile.new(Vector3.ZERO, Vector3(0.0, 0.0, -60.0), 0, 30, 1.0)
	var projectiles: Array[Projectile] = [projectile]
	view.show_projectiles(projectiles, 1.0)
	if view.bolt_count() != 1 or not view.bolt(0).visible:
		return "bolt_count or bolt is not reached through ProjectileView"
	if view.trail(0).name != ProjectileView.TRAIL_NAME:
		return "trail is not reached through ProjectileView"
	if view.light_count() < view.lit_bolts().size():
		return "the light queries are not reached through ProjectileView"
	return ""


func _check_debris_view(view: DebrisView) -> String:
	if not (view is DebrisViewEntries):
		return "DebrisView no longer extends DebrisViewEntries"
	if DebrisView.NODE_NAME != "DebrisView" or view.name != DebrisView.NODE_NAME:
		return "NODE_NAME is not reached through DebrisView"
	if view.look_error != "" or view.look().is_empty() or view.effects() == null:
		return "look, look_error or effects is not reached through DebrisView"
	var positions: Array[Vector3] = [Vector3.ZERO, Vector3(5.0, 0.0, 0.0)]
	var radii: Array[float] = [1.5, 1.0]
	var solid: Array[bool] = [true, true]
	var held: Array[bool] = [false, false]
	var seconds: Array[float] = [0.0, 0.0]
	var sizes: Array[Vector3] = [Vector3.ZERO, Vector3(2.0, 3.0, 4.0)]
	view.show_debris(positions, radii, solid, held, seconds, sizes)
	if view.entry_count() != 2 or view.entry(0).name != DebrisView.ENTRY_PREFIX + "0":
		return "entry_count or entry is not reached through DebrisView"
	if view.entry_is_box(0) or not view.entry_is_box(1) or view.entry_is_fire(0):
		return "entry_is_box or entry_is_fire is not reached through DebrisView"
	if not is_equal_approx(view.entry_radius(0), 1.5) \
			or not view.entry_size(1).is_equal_approx(Vector3(2.0, 3.0, 4.0)):
		return "entry_radius or entry_size is not reached through DebrisView"
	if view.entry_state(0) != DebrisView.EntryState.SOLID:
		return "entry_state no longer reports a solid entry"
	return ""
