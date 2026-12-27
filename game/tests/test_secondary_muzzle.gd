extends RefCounted

## Secondaries are drawn from the middle, below the eye, whichever slot fired
## them (#3150, CMB-1, GFX-2). The owner saw them "go a little bit to the
## right": both slots' shots started at the right-hand gun, though the
## simulation fires them straight along the nose. Only the drawing moves (MP-2).

const SECONDARIES: Array[String] = ["breaker_charge", "wisp_seeker", "lumen_dart"]
const SLOTS: int = 2
const EPSILON: float = 1e-4


static func _weapon(id: String) -> WeaponDef:
	return WeaponDef.parse_json(FileAccess.get_file_as_string("%s/%s.json" % [ProjectileWeaponLooks.WEAPONS_DIR, id]))


## A shot of `id` from secondary slot `slot` of ship `index`, as the simulation
## fires it from `pose`.
static func _shot(id: String, index: int, slot: int, pose: Transform3D) -> Projectile:
	var ship: ShipState = ShipState.new()
	ship.position = pose.origin
	ship.orientation = pose.basis
	return SecondaryFire.shot(ship, index, slot, _weapon(id))


static func _poses() -> Array[Transform3D]:
	return [
		Transform3D(Basis.from_euler(Vector3(0.4, 1.1, -0.7)), Vector3(5.0, 1.0, -3.0)),
		Transform3D(Basis.from_euler(Vector3(-0.9, -2.0, 1.9)), Vector3(-40.0, 6.0, 12.0)),
	]


## Ship 0 and ship 1: the pilot and another pilot of a co-op game, either way round.
func test_each_slot_starts_in_the_middle_below_the_eye_on_every_ship() -> String:
	var poses: Array[Transform3D] = _poses()
	for id: String in SECONDARIES:
		for ship: int in poses.size():
			for slot: int in SLOTS:
				var view: ProjectileView = ProjectileView.new()
				view.show_projectiles([_shot(id, ship, slot, poses[ship])] as Array[Projectile], 0.0, poses)
				var start: Vector3 = poses[ship].affine_inverse() * view.bolt(0).position
				var place: Vector3 = view.muzzles.secondary_point()
				view.free()
				if absf(start.x) > EPSILON or start.y >= 0.0 or start.z >= 0.0:
					return "ship %d slot %d: %s starts at %s, not in the middle below the eye" % [ship, slot + 1, id, start]
				if start.distance_to(place) > EPSILON:
					return "ship %d slot %d: %s starts at %s, the look file says %s" % [ship, slot + 1, id, start, place]
	return ""


func test_it_never_leaves_the_middle_and_is_on_its_line_at_converge_m() -> String:
	for slot: int in SLOTS:
		var view: ProjectileView = ProjectileView.new()
		var shot: Projectile = _shot("breaker_charge", 0, slot, Transform3D.IDENTITY)
		var shots: Array[Projectile] = [shot]
		var poses: Array[Transform3D] = [Transform3D.IDENTITY]
		view.show_projectiles(shots, 0.0, poses)
		var problem: String = ""
		while problem == "" and shot.position.length() < view.muzzles.converge_m + 1.0:
			shot.advance()
			view.show_projectiles(shots, 1.0, poses)
			var drawn: Vector3 = view.bolt(0).position
			if absf(drawn.x) > EPSILON:
				problem = "slot %d: drawn %s m to the side" % [slot + 1, drawn.x]
			elif shot.position.length() >= view.muzzles.converge_m and drawn.distance_to(shot.position) > EPSILON:
				problem = "slot %d: still at %s, the shot is at %s" % [slot + 1, drawn, shot.position]
		view.free()
		if problem != "":
			return problem
	return ""


func test_the_flash_and_the_muzzle_light_are_where_the_shot_starts() -> String:
	var poses: Array[Transform3D] = _poses()
	for ship: int in poses.size():
		for slot: int in SLOTS:
			var view: ProjectileView = ProjectileView.new()
			view.show_projectiles([_shot("breaker_charge", ship, slot, poses[ship])] as Array[Projectile], 0.0, poses)
			var start: Vector3 = view.bolt(0).position
			var flashes: Array[MeshInstance3D] = view.muzzle_flashes.shown()
			var lamp: OmniLight3D = view.muzzle_light(ship)
			var problem: String = ""
			if flashes.size() != 1 or flashes[0].position.distance_to(start) > EPSILON:
				problem = "%d flashes, not one at the shot's start" % flashes.size()
			elif lamp == null or not lamp.visible or lamp.position.distance_to(start) > EPSILON:
				problem = "the muzzle light is not at the shot's start"
			elif absf((poses[ship].affine_inverse() * lamp.position).x) > EPSILON:
				problem = "the muzzle light is to one side"
			view.free()
			if problem != "":
				return "ship %d slot %d: %s" % [ship, slot + 1, problem]
	return ""


## Both triggers held on one tick: the primaries keep their own guns.
func test_primaries_beside_secondaries_keep_their_guns() -> String:
	var shots: Array[Projectile] = []
	for slot: int in SLOTS:
		var primary: Projectile = Projectile.new(Vector3.ZERO, Vector3.FORWARD * 120.0, 0, 60, 8.0)
		primary.slot = slot
		shots.append(primary)
	for slot: int in SLOTS:
		shots.append(_shot("breaker_charge", 0, slot, Transform3D.IDENTITY))
	var view: ProjectileView = ProjectileView.new()
	view.show_projectiles(shots, 0.0, [Transform3D.IDENTITY] as Array[Transform3D])
	var look: Dictionary = ProjectileLook.parse(FileAccess.get_file_as_string(ProjectileLook.DEFAULT_FILE))
	var gun: Vector3 = Vector3(look["muzzle_side_m"], -float(look["muzzle_drop_m"]), -float(look["muzzle_forward_m"]))
	var right: Vector3 = view.bolt(0).position
	var left: Vector3 = view.bolt(1).position
	view.free()
	if right.distance_to(gun) > EPSILON or left.distance_to(gun * Vector3(-1.0, 1.0, 1.0)) > EPSILON:
		return "slot 1 fired from %s and slot 2 from %s, the guns are %s to each side" % [right, left, gun]
	return ""


func test_the_place_is_data() -> String:
	var look: Dictionary = ProjectileLook.parse(
		"{\"secondary_muzzle_drop_m\": 0.5, \"secondary_muzzle_forward_m\": 1.25}")
	if look.has("error"):
		return "the keys were refused: %s" % look["error"]
	var muzzles: BoltMuzzles = BoltMuzzles.new()
	muzzles.set_look(look)
	if not muzzles.secondary_point().is_equal_approx(Vector3(0.0, -0.5, -1.25)):
		return "the look put it at %s" % muzzles.secondary_point()
	for bad: String in ["{\"secondary_muzzle_drop_m\": -0.1}", "{\"secondary_muzzle_forward_m\": 0.1}",
			"{\"secondary_muzzle_side_m\": 0.3}"]:
		if not ProjectileLook.parse(bad).has("error"):
			return "%s was accepted" % bad
	var shipped: Dictionary = ProjectileLook.parse(FileAccess.get_file_as_string(ProjectileLook.DEFAULT_FILE))
	for key: String in ["secondary_muzzle_drop_m", "secondary_muzzle_forward_m"]:
		if not is_equal_approx(shipped[key], ProjectileLook.DEFAULTS[key]):
			return "shipped %s is %s, the default %s" % [key, shipped[key], ProjectileLook.DEFAULTS[key]]
	return ""


## Two flights fire both slots; one is also drawn. The shots and the state of
## both stay the same (MP-2).
func test_drawing_changes_no_shot_and_no_hash() -> String:
	var plain: Sim = _armed_sim()
	var watched: Sim = _armed_sim()
	var view: ProjectileView = ProjectileView.new()
	var inputs: Array[ShipInput] = [ShipInput.new()]
	inputs[0].fire_secondary = true
	var slots: Dictionary[int, bool] = {}
	var problem: String = ""
	for tick: int in 90:
		plain.step(inputs)
		watched.step(inputs)
		var ship: ShipState = watched.ships[0]
		view.show_projectiles(watched.projectiles, 0.5, [Transform3D(ship.orientation, ship.position)] as Array[Transform3D])
		for index: int in watched.projectiles.size():
			var shot: Projectile = watched.projectiles[index]
			slots[shot.secondary_slot] = true
			if shot.position != plain.projectiles[index].position or shot.velocity != plain.projectiles[index].velocity:
				problem = "tick %d: a drawn shot flies elsewhere" % tick
		if problem == "" and plain.state_hash() != watched.state_hash():
			problem = "tick %d: the drawn flight has another hash" % tick
		if problem != "":
			break
	view.free()
	if problem == "" and not (slots.has(0) and slots.has(1)):
		problem = "both slots did not fire: %s" % [slots.keys()]
	return problem


static func _armed_sim() -> Sim:
	var sim: Sim = Sim.new(3150)
	var ship: ShipState = sim.ships[0]
	ship.secondary_slots.assign([_weapon("breaker_charge"), _weapon("lumen_dart")])
	ship.secondary.fill(ship.secondary_slots)
	return sim
