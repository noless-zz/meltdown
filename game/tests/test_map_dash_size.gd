extends RefCounted

## The map in its cockpit place is larger and still covers nothing (#1712,
## GFX-2, CMF-8, ARC-4, DEV-7). The owner found the dash map a little small and
## the controller map right: every shipped cockpit raises `map_mount.size_m`,
## the hand map keeps its size, and on all four cockpits the larger map stays
## clear of every console part and frame piece. He has not chosen between the
## fixed and the ship-following turn, so both stay, with the default as it was.

const COCKPITS: Array[String] = ["anchored", "guided", "open", "glass"]
## The dash map's edge before #1712, metres.
const OLD_DASH_SIZE_M: float = 0.075
## The hand map's edge, metres: the owner called it very good, so #1712 keeps it.
const HAND_SIZE_M: float = 0.25
const CHOICE_PATH: String = "user://test_map_dash_size.json"


static func _spec(cockpit: String) -> CockpitSpec:
	return CockpitSpec.load_file("res://xr/cockpits/%s.json" % cockpit)


func test_every_cockpit_raises_the_dash_map_and_the_hand_map_keeps_its_size() -> String:
	for cockpit: String in COCKPITS:
		var spec: CockpitSpec = _spec(cockpit)
		if spec.error != "":
			return "%s: %s" % [cockpit, spec.error]
		if spec.map_mount.size_m <= OLD_DASH_SIZE_M:
			return "%s's dash map is %.3f m, not above the old %.3f m" % [cockpit, spec.map_mount.size_m, OLD_DASH_SIZE_M]
		if spec.map_mount.size_m >= HAND_SIZE_M:
			return "%s's dash map is %.3f m, as large as the hand map" % [cockpit, spec.map_mount.size_m]
	var loaded: Dictionary = MapLook.load_file(MapHologram.DEFAULT_LOOK_FILE)
	if loaded["error"] != "":
		return loaded["error"]
	var look: Dictionary = loaded["look"]
	if not is_equal_approx(float(look.get("size_m", 0.0)), HAND_SIZE_M):
		return "the hand map is %s m, was %.2f m" % [look.get("size_m"), HAND_SIZE_M]
	return ""


func test_the_dash_map_covers_no_console_part_or_frame_piece_on_any_cockpit() -> String:
	for cockpit: String in COCKPITS:
		var spec: CockpitSpec = _spec(cockpit)
		var frame: CockpitFrame = CockpitFrame.new(spec)
		var problem: String = MapConsoleClearance.mount_problem(frame)
		frame.free()
		if problem != "":
			return "%s: %s" % [cockpit, problem]
		var panel: String = MapPanelClearance.mount_problem(spec)
		if panel != "":
			return "%s: %s" % [cockpit, panel]
	return ""


## The measure itself finds a map laid over a read-out and over a pillar, so
## the test above cannot pass by measuring nothing.
func test_the_measure_finds_a_map_over_a_read_out_or_a_pillar() -> String:
	var spec: CockpitSpec = _spec("anchored")
	var frame: CockpitFrame = CockpitFrame.new(spec)
	var readout: CockpitReadout = spec.readouts[0]
	var on_readout: Vector3 = CockpitGeometry.direction(readout.yaw_deg, readout.pitch_deg) * readout.distance_m * 0.9
	var over_readout: String = MapConsoleClearance.problem(frame, on_readout, 0.03)
	var pillar: Vector2 = frame.pillar_band()
	var on_pillar: Vector3 = CockpitGeometry.direction((pillar.x + pillar.y) * 0.5, 0.0) * 0.4
	var over_pillar: String = MapConsoleClearance.problem(frame, on_pillar, 0.03)
	var clear: String = MapConsoleClearance.problem(frame, CockpitGeometry.direction(10.0, 5.0) * 0.4, 0.03)
	frame.free()
	# A neighbouring gauge may be named first; any console part will do.
	if over_readout == "":
		return "a map on %s was found clear" % readout.id
	if not over_pillar.contains("Pillars"):
		return "a map on the pillar gave \"%s\"" % over_pillar
	if clear != "":
		return "a small map in open view gave \"%s\"" % clear
	return ""


func test_both_turns_stay_and_the_default_is_unchanged() -> String:
	if MapChoice.TURNS != [MapChoice.TURN_FIXED, MapChoice.TURN_FOLLOWS]:
		return "the turns are %s" % [MapChoice.TURNS]
	if FileAccess.file_exists(CHOICE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CHOICE_PATH))
	var store: MapChoice = MapChoice.new(CHOICE_PATH)
	var default_turn: String = store.turn()
	var taken: Array[bool] = [store.choose_turn(MapChoice.TURN_FOLLOWS), store.choose_turn(MapChoice.TURN_FIXED)]
	if FileAccess.file_exists(CHOICE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CHOICE_PATH))
	MapChoice.current_turn = MapChoice.TURN_FIXED
	if default_turn != MapChoice.TURN_FIXED:
		return "the default turn is %s" % default_turn
	if taken != [true, true]:
		return "choosing each turn gave %s" % [taken]
	var listed: bool = false
	for entry: Dictionary in DevMenuSpec.load_file().entries:
		listed = listed or entry.get("kind", "") == DevMenuSpec.KIND_MAP_TURN
	if not listed:
		return "the dev menu has no map turn row"
	return ""
