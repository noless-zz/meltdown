extends RefCounted

## The armed weapons as small panels on the canopy beside the aim point
## (#2450, CMB-1, CMB-2, CMF-8, CMF-3, ARC-3, ARC-4).

const FILES: Array[String] = ["res://xr/cockpits/anchored.json", "res://xr/cockpits/guided.json",
	"res://xr/cockpits/open.json", "res://xr/cockpits/glass.json"]
const ENTRY: String = "{\"id\": \"primary\", \"trigger\": \"primary\", \"yaw_deg\": 24, \"pitch_deg\": 13, \"distance_m\": 0.4, \"size_m\": [0.032, 0.018], \"digit_m\": 0.01}"


static func _panels(text: String) -> Variant:
	var json: JSON = JSON.new()
	json.parse("[%s]" % text)
	return CockpitCanopyWeapon.parse_list(json.data, 0.6, CockpitViewBlock.CLEAR_AHEAD_DEG)


static func _frame(index: int) -> CockpitFrame:
	return CockpitFrame.new(CockpitSpec.for_preset(ComfortPresetFiles.load_number(index + 1)))


static func _weapon(id: String) -> WeaponDef:
	return WeaponDef.parse_json(FileAccess.get_file_as_string("res://data/weapons/%s.json" % id))


## A ship with `primaries` and `secondaries` slotted by id ("" for empty),
## each secondary at its starting rounds.
static func _ship(primaries: Array[String], secondaries: Array[String]) -> ShipState:
	var ship: ShipState = ShipState.new()
	for slot: int in primaries.size():
		if primaries[slot] != "":
			ship.primary_slots[slot] = _weapon(primaries[slot])
			ship.primary_ids[slot] = primaries[slot]
	for slot: int in secondaries.size():
		if secondaries[slot] != "":
			ship.secondary_slots[slot] = _weapon(secondaries[slot])
			ship.secondary.ids[slot] = secondaries[slot]
	ship.secondary.fill(ship.secondary_slots)
	return ship


## Degrees above the eye's level at which `point` is seen.
static func _elevation(point: Vector3) -> float:
	return rad_to_deg(atan2(point.y, Vector2(point.x, point.z).length()))


static func _look_color(id: String) -> Color:
	var look: Dictionary = ProjectileLook.parse_shipped(FileAccess.get_file_as_string(ProjectileLook.DEFAULT_FILE))
	return ProjectileWeaponLooks.look_for(look, id)["emission_color"]


func test_each_preset_file_has_a_primary_and_a_secondary_panel() -> String:
	for path: String in FILES:
		var spec: CockpitSpec = CockpitSpec.load_file(path)
		if spec.error != "":
			return spec.error
		var triggers: Array[String] = []
		for panel: CockpitCanopyWeapon in spec.canopy_weapons:
			triggers.append(panel.trigger)
		if triggers != [CockpitCanopyWeapon.SECONDARY, CockpitCanopyWeapon.PRIMARY]:
			return "%s has canopy weapon panels for %s" % [path, triggers]
		# The left trigger fires the secondaries, the right the primaries (0011).
		if not (spec.canopy_weapons[0].yaw_deg < 0.0 and spec.canopy_weapons[1].yaw_deg > 0.0):
			return "%s: the panels are not on their triggers' sides" % path
	return ""


func test_every_preset_keeps_the_panels_outside_its_clear_middle() -> String:
	for number: int in ComfortPresetFiles.PATHS.size():
		var spec: CockpitSpec = CockpitSpec.for_preset(ComfortPresetFiles.load_number(number + 1))
		if spec.canopy_weapons.size() != 2:
			return "preset %d has %d canopy weapon panels" % [number + 1, spec.canopy_weapons.size()]
		for panel: CockpitCanopyWeapon in spec.canopy_weapons:
			var nearest: float = panel.nearest_angle_deg()
			if nearest < CockpitViewBlock.CLEAR_AHEAD_DEG:
				return "preset %d's %s comes %.1f degrees from straight ahead" % [number + 1, panel.id, nearest]
			if absf(panel.yaw_deg) > spec.window_half_angle_h_deg or absf(panel.pitch_deg) > spec.window_half_angle_v_deg:
				return "preset %d's %s is outside its window" % [number + 1, panel.id]
			# Clear of the shield and energy bars and their numbers under them.
			for bar: CockpitCanopyBar in spec.canopy_bars:
				var top: Vector2 = bar.number_centre() + Vector2(0.0, bar.digit_m * 0.5)
				var bar_top: Vector3 = bar.place() * Vector3(top.x, top.y, 0.0)
				var bottom: Vector3 = panel.place() * Vector3(0.0, -panel.size_m.y * 0.5, 0.0)
				if signf(bar.yaw_deg) == signf(panel.yaw_deg) and _elevation(bottom) <= _elevation(bar_top):
					return "preset %d's %s overlaps the %s bar" % [number + 1, panel.id, bar.id]
	return ""


func test_a_panel_in_the_clear_middle_or_bad_entries_are_refused() -> String:
	var good: Variant = _panels(ENTRY)
	if good is String:
		return "the sample panel was refused: %s" % good
	var cases: Dictionary[String, String] = {
		ENTRY.replace("\"yaw_deg\": 24, \"pitch_deg\": 13", "\"yaw_deg\": 8, \"pitch_deg\": 5"): "from straight ahead",
		ENTRY.replace("\"trigger\": \"primary\"", "\"trigger\": \"left\""): "trigger",
		ENTRY.replace(", \"digit_m\": 0.01", ""): "digit_m is missing",
		ENTRY.replace("\"digit_m\": 0.01", "\"digit_m\": 0.025"): "taller than the panel",
		ENTRY.replace("\"distance_m\": 0.4", "\"distance_m\": 0.7"): "distance_m",
		ENTRY.replace("[0.032, 0.018]", "[0.2, 0.018]"): "width",
		ENTRY + ", " + ENTRY: "used twice",
		ENTRY.replace("\"trigger\"", "\"slot\""): "unknown key",
	}
	for text: String in cases:
		var parsed: Variant = _panels(text)
		if not (parsed is String and str(parsed).contains(cases[text])):
			return "expected a message with \"%s\", got %s" % [cases[text], parsed]
	return ""


func test_the_panels_show_the_lead_weapons_and_follow_a_switch() -> String:
	var frame: CockpitFrame = _frame(0)
	var canopy: CanopyWeapons = CanopyWeapons.of_frame(frame)
	var ship: ShipState = _ship(["needle_gun", "pulse_cannon"], ["wisp_seeker", ""])
	CanopyWeapons.feed(frame, ConsoleReadoutValues.take(ship, null, null))
	var primary: CanopyWeaponFace = canopy.faces["primary"]
	var secondary: CanopyWeaponFace = canopy.faces["secondary"]
	var problem: String = ""
	if primary.weapon != "needle_gun" or primary.slot != 1 or primary.rounds != -1:
		problem = "primary shows %s in slot %d with %d rounds" % [primary.weapon, primary.slot, primary.rounds]
	elif secondary.weapon != "wisp_seeker" or secondary.rounds != ship.secondary.ammo[0] or secondary.rounds <= 0:
		problem = "secondary shows %s with %d rounds" % [secondary.weapon, secondary.rounds]
	elif primary.icon != "weapon/needle_gun" or secondary.icon != "weapon/wisp_seeker":
		problem = "the icons are %s and %s" % [primary.icon, secondary.icon]
	# The pilot slots a pulse cannon over the needle gun: the panel follows.
	ship.primary_slots[0] = _weapon("pulse_cannon")
	ship.primary_ids[0] = "pulse_cannon"
	var builds: int = canopy.builds
	CanopyWeapons.feed(frame, ConsoleReadoutValues.take(ship, null, null))
	if problem == "" and (canopy.faces["primary"].weapon != "pulse_cannon" or canopy.builds != builds + 1):
		problem = "after the switch the primary shows %s (%d builds)" % [canopy.faces["primary"].weapon,
			canopy.builds - builds]
	# One round fired changes the number.
	ship.secondary.ammo[0] -= 1
	CanopyWeapons.feed(frame, ConsoleReadoutValues.take(ship, null, null))
	if problem == "" and canopy.faces["secondary"].rounds != ship.secondary.ammo[0]:
		problem = "after a shot the secondary reads %d of %d" % [canopy.faces["secondary"].rounds, ship.secondary.ammo[0]]
	frame.free()
	return problem


func test_a_secondary_fired_empty_hands_over_or_reads_zero_dimmed() -> String:
	var two: ShipState = _ship([], ["wisp_seeker", "wisp_seeker"])
	two.secondary.ammo[0] = 0
	var handed: CanopyWeaponFace = CanopyWeaponFace.of(CockpitCanopyWeapon.SECONDARY, ConsoleReadoutValues.take(two, null, null))
	if handed.slot != 2 or handed.dim:
		return "with slot 1 empty of rounds the panel shows slot %d (dim %s)" % [handed.slot, handed.dim]
	two.secondary.ammo[1] = 0
	var spent: CanopyWeaponFace = CanopyWeaponFace.of(CockpitCanopyWeapon.SECONDARY, ConsoleReadoutValues.take(two, null, null))
	if spent.slot != 1 or spent.rounds != 0 or not spent.dim or spent.color == spent.look_color:
		return "with every round fired the panel shows slot %d, %d rounds, dim %s" % [spent.slot, spent.rounds, spent.dim]
	var none: CanopyWeaponFace = CanopyWeaponFace.of(CockpitCanopyWeapon.PRIMARY, ConsoleReadoutValues.take(two, null, null))
	if none.slot != 0 or none.icon != ConsoleReadoutLook.EMPTY_SLOT or none.rounds != -1:
		return "no primary shows %s" % none.key()
	return ""


func test_colours_come_from_the_weapons_look_row() -> String:
	var frame: CockpitFrame = _frame(2)
	var canopy: CanopyWeapons = CanopyWeapons.of_frame(frame)
	var ship: ShipState = _ship(["needle_gun", ""], ["wisp_seeker", ""])
	CanopyWeapons.feed(frame, ConsoleReadoutValues.take(ship, null, null))
	var problem: String = ""
	for pair: Array in [["primary", "needle_gun"], ["secondary", "wisp_seeker"]]:
		var face: CanopyWeaponFace = canopy.faces[pair[0]]
		var want: Color = _look_color(pair[1])
		if not face.color.is_equal_approx(want):
			problem = "%s is drawn %s, its look row says %s" % [pair[0], face.color, want]
		var parts: Array = canopy.part_colors[pair[0]]
		if problem == "" and parts.is_empty():
			problem = "%s draws no icon" % pair[0]
		for color: Color in parts:
			# Each part is the row's colour at a share of its brightness.
			var share: float = color.r / want.r if want.r > 0.0 else color.g / want.g
			if problem == "" and (share < CanopyWeapons.PART_FLOOR - 0.001 or share > 1.001
					or not Color(want.r * share, want.g * share, want.b * share).is_equal_approx(color)):
				problem = "%s's icon part %s is not its row's colour %s" % [pair[0], color, want]
	if problem == "" and canopy.faces["primary"].color.is_equal_approx(canopy.faces["secondary"].color):
		problem = "two weapons with different rows share a colour"
	frame.free()
	return problem


func test_the_panels_add_at_most_two_draw_calls() -> String:
	for index: int in FILES.size():
		var frame: CockpitFrame = _frame(index)
		var canopy: CanopyWeapons = CanopyWeapons.of_frame(frame)
		CanopyWeapons.feed(frame, ConsoleReadoutValues.take(_ship(["needle_gun", "arc_lance"], ["wisp_seeker", ""]), null, null))
		var draws: int = 0
		var nested: int = 0
		var built_in_code: bool = true
		for node: GeometryInstance3D in canopy.draw_nodes():
			var mesh: Mesh = (node as MeshInstance3D).mesh
			draws += mesh.get_surface_count()
			built_in_code = built_in_code and mesh.resource_path == ""
			nested += node.get_child_count()
		frame.free()
		if draws > 2 or draws == 0 or nested != 0 or not built_in_code:
			return "preset %d's panels draw %d surfaces (%d nested, built in code %s)" % [index + 1, draws, nested,
				built_in_code]
	return ""


func test_the_panels_hang_from_the_cockpit_and_are_fed_the_console_snapshot() -> String:
	for index: int in FILES.size():
		var frame: CockpitFrame = _frame(index)
		var canopy: CanopyWeapons = CanopyWeapons.of_frame(frame)
		var owned: bool = canopy != null and canopy.get_parent() == frame
		frame.free()
		if not owned:
			return "preset %d's panels are not a child of its cockpit frame" % (index + 1)
	var source: String = FileAccess.get_file_as_string("res://xr/canopy_weapons.gd")
	if source.contains("Camera3D") or source.contains("ShipState") or source.contains("Sim"):
		return "the panels mention a camera or the simulation"
	var wiring: String = FileAccess.get_file_as_string("res://combat_wiring.gd")
	if not wiring.contains("ConsoleReadouts.feed(frame, readout_values)\n\tCanopyWeapons.feed(frame, readout_values)"):
		return "the scene does not feed the panels the console's snapshot"
	return ""


func test_a_steady_face_never_rebuilds() -> String:
	var frame: CockpitFrame = _frame(3)
	var canopy: CanopyWeapons = CanopyWeapons.of_frame(frame)
	var ship: ShipState = _ship(["needle_gun", ""], ["wisp_seeker", ""])
	CanopyWeapons.feed(frame, ConsoleReadoutValues.take(ship, null, null))
	var builds: int = canopy.builds
	var mesh: ArrayMesh = canopy.panel_mesh()
	for frame_index: int in 30:
		CanopyWeapons.feed(frame, ConsoleReadoutValues.take(ship, null, null))
	var steady: bool = canopy.builds == builds and canopy.panel_mesh() == mesh
	var lit: int = canopy.lit_segments["secondary"]
	var extra: int = canopy.builds - builds
	frame.free()
	if not steady:
		return "a steady loadout built the panels %d more times" % extra
	if lit == 0:
		return "the secondary's rounds light no segment"
	return ""
