class_name ProjectileView
extends ProjectileViewPool

## Draws the simulation's projectiles as glowing bolts (CMB-1). Mines are dark
## and weapons are a main light source (LGT-1), so bolts are unshaded and
## emissive. It only reads the projectiles it is given, so the view cannot
## change what the authoritative simulation decided (MP-2). Bolts are pooled,
## so a burst of fire reuses hidden nodes.
##
## The bolts nearest the viewer carry real lights from a budgeted pool
## (`BoltLights`, PRF-1). A ship's bolts are drawn from its muzzles
## (`BoltMuzzles`, #602) with a flash there, and a bolt that ends on something
## gets an impact flash (`BoltFlashes`). Each weapon draws its bolts with its
## own shape, colour and trail (`BoltMeshes`), and what a bolt ended on shows as
## sparks, a scorch or a hit (`BoltImpacts`, #1309). The look lives in
## `res://view/projectile_look.json` (`ProjectileLook`) so the owner can change it.


func _init() -> void:
	name = NODE_NAME
	_lamps = BoltLights.new(self)
	add_child(muzzle_flashes)
	add_child(impact_flashes)
	add_child(impacts)
	load_look()


func _process(delta: float) -> void:
	_lamps.age_muzzles(delta)


## Applies the look file at `path`. A missing or rejected file leaves the default
## look, sets `look_error` (returned) and pushes a warning naming the field.
func load_look(path: String = DEFAULT_LOOK_FILE) -> String:
	var values: Dictionary = {"error": "file not found"}
	if FileAccess.file_exists(path):
		values = ProjectileLook.parse_shipped(FileAccess.get_file_as_string(path))
	look_error = ""
	var look: Dictionary = values
	if values.has("error"):
		look_error = "%s: %s" % [path, values["error"]]
		push_warning("ProjectileView uses the default look; %s" % look_error)
		look = ProjectileLook.DEFAULTS.duplicate()
		look[ProjectileLook.WEAPONS_KEY] = {}
	_look = look
	for key: String in ["bolt_length_m", "bolt_radius_m", "emission_color", "max_lights",
			"light_range", "light_energy"]:
		set(key, look[key])
	muzzles.set_look(look)
	muzzle_flashes.set_look(look["muzzle_flash_radius_m"], look["muzzle_flash_s"], emission_color)
	impact_flashes.set_look(look["impact_flash_radius_m"], look["impact_flash_s"], look["impact_color"])
	impacts.set_look(look)
	meshes.set_look(look)
	_weapons = {}
	_apply_look()
	return look_error


## Draws one bolt per projectile, `alpha` (0..1) of the way from the previous
## tick to the current one; one fired this tick, not yet moved, is drawn where
## it is. Never writes to `projectiles` (MP-2). `ship_poses[i]`, when given, is
## ship `i`'s pose (eye at its origin): its bolts start at the muzzle of the
## slot that fired them (slot 1 right, slot 2 left, #1261), and close onto the simulated line within `converge_m` (#602).
## A bolt that vanishes with range left ended on something: an impact flash.
func show_projectiles(projectiles: Array[Projectile], alpha: float,
		ship_poses: Array[Transform3D] = []) -> void:
	var blend: float = clampf(alpha, 0.0, 1.0)
	muzzle_flashes.boxes = boxes
	impact_flashes.boxes = boxes
	impacts.set_boxes(boxes)
	while _bolts.size() < projectiles.size():
		_add_bolt()
	var seen: Dictionary[Projectile, Vector3] = {}
	var offsets: Dictionary[Projectile, Vector3] = {}
	var positions: Array[Vector3] = []
	var shown: Array[bool] = []
	for index: int in projectiles.size():
		var projectile: Projectile = projectiles[index]
		var bolt: MeshInstance3D = _bolts[index]
		shown.append(projectile != null)
		if projectile == null:
			bolt.visible = false
			positions.append(bolt.position)
			continue
		var first_position: Vector3 = _first_seen.get(projectile, projectile.position)
		seen[projectile] = first_position
		if not _weapons.has(projectile):
			_weapons[projectile] = ProjectileWeaponLooks.weapon_of(projectile, _ships, _robots, weapon_rows())
		offsets[projectile] = _offsets[projectile] if _offsets.has(projectile) \
			else _new_bolt_offset(projectile, ship_poses)
		var drawn: Vector3 = projectile.position
		if first_position != projectile.position:
			drawn += projectile.velocity * ShipState.TICK_DT * (blend - 1.0)
		drawn += offsets[projectile] * muzzles.weight(drawn.distance_to(first_position))
		bolt.transform = Transform3D(bolt_basis(projectile.velocity), drawn)
		bolt.mesh = meshes.head(_weapons[projectile])
		_show_trail(bolt, _weapons[projectile], drawn.distance_to(first_position + offsets[projectile]))
		var look: Dictionary = meshes.look(_weapons[projectile])
		# The trail is the bolt's child, so the bolt reaches as far as its trail.
		bolt.visible = VisibleBoxes.allows(boxes, drawn,
			float(look["bolt_length_m"]) + float(look["trail_length_m"]))
		positions.append(drawn)
	for index: int in range(projectiles.size(), _bolts.size()):
		_bolts[index].visible = false
	for gone: Projectile in _first_seen:
		if not seen.has(gone):
			_on_bolt_gone(gone, ship_poses)
			_weapons.erase(gone)
	_first_seen = seen
	_offsets = offsets
	muzzle_flashes.follow(ship_poses)
	_lamps.follow_muzzles(ship_poses)
	_lamps.light_nearest(positions, shown, max_lights, light_range, light_energy, emission_color)


func _add_bolt() -> void:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = "%s%d" % [BOLT_PREFIX, _bolts.size()]
	instance.mesh = meshes.head(ProjectileWeaponLooks.NO_WEAPON)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visible = false
	var trail_node: MeshInstance3D = MeshInstance3D.new()
	trail_node.name = TRAIL_NAME
	trail_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail_node.visible = false
	instance.add_child(trail_node)
	add_child(instance)
	_bolts.append(instance)


func _apply_look() -> void:
	_lamps.apply_look(max_lights, light_range, light_energy, emission_color)
	for instance: MeshInstance3D in _bolts:
		instance.mesh = meshes.head(ProjectileWeaponLooks.NO_WEAPON)


## Shows the trail behind `bolt`, drawn with `weapon`'s look, no longer than
## the `flown_m` the bolt has come from its muzzle, so a new shot's trail never
## reaches back into the cockpit.
func _show_trail(bolt_node: MeshInstance3D, weapon: String, flown_m: float) -> void:
	var trail_node: MeshInstance3D = bolt_node.get_node(TRAIL_NAME) as MeshInstance3D
	var look: Dictionary = meshes.look(weapon)
	var length: float = minf(float(look["trail_length_m"]), flown_m)
	trail_node.visible = length > 0.001
	if not trail_node.visible:
		return
	var radius: float = float(look["bolt_radius_m"]) * BoltMeshes.TRAIL_RADIUS_SHARE
	trail_node.mesh = meshes.trail(weapon)
	trail_node.transform = Transform3D(Basis.from_scale(Vector3(radius, length, radius)),
		Vector3(0.0, -(float(look["bolt_length_m"]) + length) * 0.5, 0.0))


## The muzzle offset of a bolt shown for the first time: the muzzle of the
## slot that fired it, turned by that ship's pose, or none. Starts that
## muzzle's flash and the ship's muzzle light (#2367).
func _new_bolt_offset(projectile: Projectile, ship_poses: Array[Transform3D]) -> Vector3:
	var ship: int = projectile.owner_index
	if projectile.is_robot_owned() or ship >= ship_poses.size():
		return Vector3.ZERO
	var local: Vector3 = muzzles.for_slot(projectile.slot)
	var look: Dictionary = meshes.look(_weapons.get(projectile, ProjectileWeaponLooks.NO_WEAPON))
	muzzle_flashes.flash(ship_poses[ship] * local, ship, local, look["muzzle_flash_radius_m"])
	_lamps.fire_muzzle(ship, ship_poses[ship] * local, local, look)
	return ship_poses[ship].basis * local


## A bolt shown last call is gone. With a tick of range left it ended on a
## robot, the reactor, debris, a wall or a ship, somewhere along that tick
## (`BoltImpacts.classify`). Anything but a robot or ship gets the impact flash,
## and a blast shot gets it on anything, each at its weapon's flash size.
func _on_bolt_gone(gone: Projectile, ship_poses: Array[Transform3D]) -> void:
	if gone.ticks_left <= 1:
		return  # Its range ran out in open space.
	var end: Array = BoltImpacts.classify(gone, ship_poses, _robots, _walls)
	var look: Dictionary = meshes.look(_weapons.get(gone, ProjectileWeaponLooks.NO_WEAPON))
	# A blast bursts on whatever it struck, at its weapon's own size (#1683).
	if end[0] == BoltImpacts.Kind.WALL or gone.blast_radius > 0.0:
		impact_flashes.flash(end[1], -1, Vector3.ZERO, look["impact_flash_radius_m"])
	impacts.strike(end[0], end[1], end[2], look["spark_color"])
