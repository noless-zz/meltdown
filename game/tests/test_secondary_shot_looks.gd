extends RefCounted

## Each secondary shot is drawn and sounded as itself (#1683, CMB-1, AUD-1,
## GFX-2, ARC-3, ARC-4): a shot from a secondary slot names that slot's
## secondary for the look and the sound whatever primary sits in slot 1, a
## primary shot is unchanged, both secondaries' shot cues reach the player,
## the shipped look file must hold a row for every shipped secondary, and the
## Breaker Charge bursts at its blast radius on whatever it strikes.

const SECONDARIES: Array[String] = ["breaker_charge", "wisp_seeker"]
## Every shipped secondary, the flare (#1603) included, by file name.
const SHIPPED: Array[String] = ["breaker_charge", "lumen_dart", "wisp_seeker"]


static func _ship(primaries: Array[String]) -> ShipState:
	var ship: ShipState = ShipState.new()
	ship.primary_ids.assign(primaries)
	ship.secondary.ids.assign(["breaker_charge", "wisp_seeker"])
	return ship


static func _shot(slot: int, secondary_slot: int, velocity: Vector3 = Vector3(0.0, 0.0, -60.0),
		ticks_left: int = 40) -> Projectile:
	var shot: Projectile = Projectile.new(Vector3.ZERO, velocity, 0, ticks_left, 10.0)
	shot.slot = slot
	shot.secondary_slot = secondary_slot
	return shot


func _shipped_text() -> String:
	return FileAccess.get_file_as_string(ProjectileLook.DEFAULT_FILE)


func test_a_secondary_shot_is_its_secondary_for_look_and_sound_whatever_the_primary() -> String:
	for primary: String in ["pulse_cannon", "needle_gun", "slug_thrower", ""]:
		var ships: Array[ShipState] = [_ship([primary, "arc_lance"])]
		for secondary_slot: int in 2:
			var shot: Projectile = _shot(0, secondary_slot)
			var expected: String = SECONDARIES[secondary_slot]
			var look: String = ProjectileWeaponLooks.weapon_of(shot, ships, [], {})
			if look != expected:
				return "secondary slot %d with %s in slot 1 looks like %s" % [secondary_slot + 1, primary, look]
			var cues: Array[SoundCueHit] = SoundCueEvents.new().feed([], [shot] as Array[Projectile], ships)
			if cues.size() != 1 or cues[0].cue != SoundCueTable.shot_cue(expected):
				return "secondary slot %d with %s in slot 1 sounded %s" % [secondary_slot + 1, primary,
					cues[0].cue if not cues.is_empty() else "nothing"]
	return ""


func test_a_primary_shot_is_unchanged() -> String:
	var ships: Array[ShipState] = [_ship(["pulse_cannon", "needle_gun"])]
	for slot: int in 2:
		var shot: Projectile = _shot(slot, -1)
		var expected: String = ships[0].primary_ids[slot]
		if ProjectileWeaponLooks.weapon_of(shot, ships, [], {}) != expected:
			return "primary slot %d is not drawn as %s" % [slot + 1, expected]
		var cues: Array[SoundCueHit] = SoundCueEvents.new().feed([], [shot] as Array[Projectile], ships)
		if cues[0].cue != SoundCueTable.shot_cue(expected):
			return "primary slot %d sounded %s" % [slot + 1, cues[0].cue]
	if ShotWeapon.of(Projectile.new(Vector3.ZERO, Vector3.UP, Projectile.robot_owner(0), 5, 1.0),
			ships) != ShotWeapon.UNKNOWN:
		return "a robot's shot was given a ship's weapon"
	return ""


func test_both_secondary_shots_reach_the_cue_player() -> String:
	var player: SoundCues = SoundCues.new()
	player.enabled = true
	var ships: Array[ShipState] = [_ship(["pulse_cannon", ""])]
	var played: Array[String] = player.feed([], [_shot(0, 0), _shot(0, 1)] as Array[Projectile], ships)
	player.free()
	var expected: Array[String] = ["SHOT_FIRED:breaker_charge", "SHOT_FIRED:wisp_seeker"]
	return "" if played == expected else "played %s, expected %s" % [played, expected]


func test_each_secondary_has_its_own_fire_and_impact_cue() -> String:
	var table: SoundCueTable = SoundCueTable.load_file()
	for id: String in SECONDARIES:
		for cue: String in [SoundCueTable.shot_cue(id), SoundCueTable.impact_cue(id)]:
			if not table.cues.has(cue):
				return "%s has no row of its own" % cue
	if table.cue(SoundCueTable.impact_cue("pulse_cannon")) != table.cues[SoundCueTable.BOLT_IMPACT]:
		return "a weapon without an impact row does not fall back to BOLT_IMPACT"
	var cues: SoundCueEvents = SoundCueEvents.new()
	var ships: Array[ShipState] = [_ship(["pulse_cannon", ""])]
	cues.feed([], [_shot(0, 1)] as Array[Projectile], ships)
	var ended: Array[SoundCueHit] = cues.feed([], [], ships)
	if ended.size() != 1 or ended[0].cue != "BOLT_IMPACT:wisp_seeker":
		return "a Wisp Seeker on a wall sounded %s" % [ended.map(func(hit: SoundCueHit) -> String: return hit.cue)]
	return ""


func test_the_shipped_look_has_a_row_for_every_shipped_secondary() -> String:
	if ProjectileWeaponLooks.shipped_secondaries() != SHIPPED:
		return "shipped secondaries are %s" % [ProjectileWeaponLooks.shipped_secondaries()]
	var look: Dictionary = ProjectileLook.parse_shipped(_shipped_text())
	if look.has("error"):
		return str(look["error"])
	var seen: Array[String] = []
	for weapon: String in (look[ProjectileLook.WEAPONS_KEY] as Dictionary):
		var merged: Dictionary = ProjectileWeaponLooks.look_for(look, weapon)
		var key: String = "%s %s %s" % [merged["bolt_shape"], merged["emission_color"], merged["bolt_length_m"]]
		if seen.has(key):
			return "%s looks like another weapon: %s" % [weapon, key]
		seen.append(key)
	return ""


func test_a_look_file_without_a_secondarys_row_is_refused_naming_it() -> String:
	for id: String in SECONDARIES:
		var data: Dictionary = JSON.parse_string(_shipped_text())
		(data[ProjectileLook.WEAPONS_KEY] as Dictionary).erase(id)
		var error: String = str(ProjectileLook.parse_shipped(JSON.stringify(data)).get("error", ""))
		if not ("\"%s\"" % id) in error:
			return "without %s the file gave \"%s\"" % [id, error]
	var path: String = "user://test_secondary_shot_looks.json"
	var data: Dictionary = JSON.parse_string(_shipped_text())
	(data[ProjectileLook.WEAPONS_KEY] as Dictionary).erase("wisp_seeker")
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	var view: ProjectileView = ProjectileView.new()
	var refused: String = view.load_look(path)
	view.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return "" if "wisp_seeker" in refused else "the view took the file: \"%s\"" % refused


func test_the_breaker_charge_bursts_at_its_blast_radius_on_a_robot() -> String:
	var weapon: WeaponDef = WeaponDef.parse_json(FileAccess.get_file_as_string("res://data/weapons/breaker_charge.json"))
	var look: Dictionary = ProjectileWeaponLooks.look_for(ProjectileLook.parse(_shipped_text()), "breaker_charge")
	if not is_equal_approx(float(look["impact_flash_radius_m"]), weapon.blast_radius):
		return "the blast flash is %s m, the blast %s m" % [look["impact_flash_radius_m"], weapon.blast_radius]
	var def: RobotDef = RobotDef.new()
	def.radius = 1.0
	var robots: Array[RobotState] = [RobotState.new(def, Vector3(0.0, 0.0, -1.5))]
	var result: String = ""
	for case: Array in [[0, 1], [-1, 0]]:
		var view: ProjectileView = ProjectileView.new()
		view.set_scene([_ship(["pulse_cannon", ""])] as Array[ShipState], robots, null)
		var shot: Projectile = _shot(0, case[0])
		shot.blast_radius = weapon.blast_radius if case[0] == 0 else 0.0
		view.show_projectiles([shot] as Array[Projectile], 1.0, [Transform3D.IDENTITY])
		view.show_projectiles([] as Array[Projectile], 1.0, [Transform3D.IDENTITY])
		var flashes: Array[MeshInstance3D] = view.impact_flashes.shown()
		if result == "" and flashes.size() != case[1]:
			result = "%d impact flashes on a robot hit, expected %d" % [flashes.size(), case[1]]
		if result == "" and case[1] == 1 and not is_equal_approx(flashes[0].scale.x, weapon.blast_radius):
			result = "the blast flashed at %s m" % flashes[0].scale.x
		view.free()
	return result


func test_the_view_draws_a_secondary_bolt_with_its_own_mesh() -> String:
	var view: ProjectileView = ProjectileView.new()
	view.set_scene([_ship(["pulse_cannon", "needle_gun"])] as Array[ShipState], [], null)
	view.show_projectiles([_shot(0, 0), _shot(0, 1), _shot(0, -1)] as Array[Projectile], 1.0,
		[Transform3D.IDENTITY])
	var result: String = ""
	for index: int in 3:
		var expected: String = ["breaker_charge", "wisp_seeker", "pulse_cannon"][index]
		if result == "" and view.bolt(index).mesh != view.meshes.head(expected):
			result = "bolt %d is not drawn as %s" % [index, expected]
	view.free()
	return result
