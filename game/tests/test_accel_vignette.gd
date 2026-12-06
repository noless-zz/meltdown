extends RefCounted

## The speed-change vignette (#1607, CMF-1, CMF-2, CMF-6, ARC-3, ARC-4): the
## comfort table's "Acceleration feel: Softened" row on presets 1 and 2. The
## strength for a range of velocity changes at each slider value, nothing on
## presets 3 and 4, switching off removes it, it adds to the rotation and
## motion vignette, its numbers are data, and the ship flies to the same
## hash with it off, on, or at any strength.

const FRAME: float = 1.0 / 90.0
const Swivel := preload("res://tests/test_dev_menu_swivel.gd")


static func _ship(speed: float) -> ShipState:
	var ship: ShipState = ShipState.new()
	ship.velocity = Vector3(0.0, 0.0, -speed)
	return ship


## Two ships one tick apart whose velocity changed at `rate` m/s².
static func _pair(rate: float, speed: float = 10.0) -> Array[ShipState]:
	return [_ship(speed), _ship(speed + rate * ShipState.TICK_DT)]


func test_the_shipped_feel_file_holds_the_accel_numbers() -> String:
	var feel: VignetteFeel = VignetteFeel.load_file()
	if feel.error != "":
		return feel.error
	var wanted: Dictionary[String, float] = {"accel_start_m_per_s2": 20.0, "accel_full_m_per_s2": 80.0,
		"accel_strongest": 0.5, "accel_close_seconds": 0.03, "accel_open_seconds": 0.4}
	for key: String in wanted:
		if not is_equal_approx(float(feel.get(key)), wanted[key]):
			return "%s is %s, not %s" % [key, feel.get(key), wanted[key]]
	return ""


func test_bad_accel_numbers_are_rejected_by_name() -> String:
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VignetteFeel.DEFAULT_FILE))
	var cases: Array = [["accel_strongest", 0.0], ["accel_strongest", 1.5], ["accel_open_seconds", 0.0],
		["accel_close_seconds", "fast"], ["accel_full_m_per_s2", 10.0]]
	for case: Array in cases:
		var data: Dictionary = good.duplicate()
		data[case[0]] = case[1]
		var feel: VignetteFeel = VignetteFeel.parse_json(JSON.stringify(data))
		if not feel.error.contains(str(case[0])):
			return "%s = %s gave '%s'" % [case[0], case[1], feel.error]
	var missing: Dictionary = good.duplicate()
	missing.erase("accel_start_m_per_s2")
	if not VignetteFeel.parse_json(JSON.stringify(missing)).error.contains("accel_start_m_per_s2"):
		return "a file without accel_start_m_per_s2 was accepted"
	return ""


## The strength asked for over a range of velocity changes, at every slider
## step: none below the start, the slider's value at and beyond the full,
## linear in between and never above the slider.
func test_strength_for_a_range_of_changes_at_each_slider_value() -> String:
	var feel: VignetteFeel = VignetteFeel.new()
	var steps: int = roundi((AccelVignette.HIGHEST - AccelVignette.LOWEST) / AccelVignette.STEP) + 1
	for i: int in steps:
		var strongest: float = AccelVignette.LOWEST + AccelVignette.STEP * i
		for rate: float in [0.0, 10.0, 20.0, 35.0, 50.0, 65.0, 80.0, 200.0, 2000.0]:
			var asked: float = AccelVignette.ask(feel, rate, strongest)
			var expected: float = strongest * clampf((rate - 20.0) / 60.0, 0.0, 1.0)
			if not is_equal_approx(asked, expected) or asked > strongest + 0.000001:
				return "slider %.1f, %.0f m/s² asked %s, not %s" % [strongest, rate, asked, expected]
	return ""


func test_the_change_rate_counts_speed_and_direction() -> String:
	var pair: Array[ShipState] = _pair(60.0)
	if not is_equal_approx(AccelVignette.change_rate(pair[0], pair[1]), 60.0):
		return "a 60 m/s² speed-up read %s" % AccelVignette.change_rate(pair[0], pair[1])
	var sideways: ShipState = _ship(0.0)
	sideways.velocity = Vector3(1.0, 0.0, 0.0)
	if not is_equal_approx(AccelVignette.change_rate(_ship(0.0), sideways), 1.0 / ShipState.TICK_DT):
		return "a 1 m/s shove sideways read %s" % AccelVignette.change_rate(_ship(0.0), sideways)
	if AccelVignette.change_rate(null, sideways) != 0.0:
		return "a missing ship read a change"
	return ""


## A boost (about 70 m/s²) and a hard stop (a coast from boost speed, about 70)
## close it; it opens again once the speed settles; ordinary cruising never closes it.
func test_it_closes_on_a_sharp_change_and_opens_again() -> String:
	var feel: VignetteFeel = VignetteFeel.new()
	var accel: AccelVignette = AccelVignette.new()
	var preset: ComfortPreset = ComfortPresetFiles.load_number(1)
	accel.strongest = 0.5
	for i: int in 30:
		accel.advance(preset, feel, 0.0, false, FRAME)
	if accel.shown != 0.0:
		return "cruising showed %s" % accel.shown
	for i: int in 30:
		accel.advance(preset, feel, 70.0, false, FRAME)
	var closed: float = accel.shown
	if absf(closed - AccelVignette.ask(feel, 70.0, 0.5)) > 0.01:
		return "a boost closed it to %s" % closed
	var last: float = closed
	for i: int in 180:
		accel.advance(preset, feel, 0.0, false, FRAME)
		if accel.shown > last:
			return "it closed further after the change stopped"
		last = accel.shown
	if accel.shown > AccelVignette.OPEN_FLOOR:
		return "two seconds after the stop it still showed %s" % accel.shown
	return ""


func test_only_presets_one_and_two_offer_it() -> String:
	var feel: VignetteFeel = VignetteFeel.new()
	for number: int in [1, 2, 3, 4]:
		var preset: ComfortPreset = ComfortPresetFiles.load_number(number)
		var accel: AccelVignette = AccelVignette.new()
		for i: int in 30:
			accel.advance(preset, feel, 500.0, false, FRAME)
		var offered: bool = number <= 2
		if AccelVignette.allowed(preset) != offered or (accel.shown > 0.0) != offered:
			return "preset %d: allowed %s, showed %s" % [number, AccelVignette.allowed(preset), accel.shown]
	return ""


func test_switching_off_removes_it_at_once() -> String:
	var feel: VignetteFeel = VignetteFeel.new()
	var preset: ComfortPreset = ComfortPresetFiles.load_number(1)
	var accel: AccelVignette = AccelVignette.new()
	for i: int in 30:
		accel.advance(preset, feel, 500.0, false, FRAME)
	if accel.shown <= 0.0:
		return "a jolt on preset 1 showed nothing"
	accel.enabled = false
	accel.advance(preset, feel, 500.0, false, FRAME)
	if accel.shown != 0.0 or accel.target != 0.0:
		return "switched off it still showed %s" % accel.shown
	return ""


## It adds to the rotation and motion row: the row's own part is what it was
## without it, and the node shows both together, capped at full.
func test_it_adds_to_the_row_and_never_replaces_it() -> String:
	var preset: ComfortPreset = ComfortPresetFiles.load_number(1)  # Its row shows travel too.
	var plain: VignetteWiring = VignetteWiring.new()
	plain.accel.enabled = false
	var both: VignetteWiring = VignetteWiring.new()
	both.accel.strongest = 0.5
	var pair: Array[ShipState] = _pair(80.0)
	for i: int in 20:
		plain.advance(preset, pair[0], pair[1], 0.5, false, false, FRAME)
		both.advance(preset, pair[0], pair[1], 0.5, false, false, FRAME)
	if plain.row_shown <= 0.0 or not is_equal_approx(both.row_shown, plain.row_shown):
		return "the row showed %s alone and %s beside it" % [plain.row_shown, both.row_shown]
	if both.accel.shown <= 0.0 or not is_equal_approx(both.shown, minf(plain.shown + both.accel.shown, 1.0)):
		return "shown %s is not the row %s plus %s" % [both.shown, plain.shown, both.accel.shown]
	both.accel.strongest = 1.0
	for i: int in 60:
		both.advance(preset, _ship(30.0), _ship(30.0 + 200.0 * ShipState.TICK_DT), 0.5, false, false, FRAME)
	if both.shown > 1.0 or both.target > 1.0:
		return "the sum went past full: %s" % both.shown
	return ""


func test_slider_steps_stop_at_the_ends() -> String:
	var value: DevMenuValueAccelStrength = DevMenuValueAccelStrength.new()
	value.strongest = 0.5
	value.step(1)
	if not is_equal_approx(value.strongest, 0.6) or value.confirmed() != "accel_strength:60":
		return "one step up gave %s (%s)" % [value.strongest, value.confirmed()]
	for i: int in 20:
		value.step(1)
	if not is_equal_approx(value.strongest, AccelVignette.HIGHEST) or value.plain_text() != "100%":
		return "the top is %s" % value.strongest
	for i: int in 20:
		value.step(-1)
	if not is_equal_approx(value.strongest, AccelVignette.LOWEST) or value.drawing() != DevMenuValue.DRAW_BAR:
		return "the bottom is %s" % value.strongest
	return ""


## The rows exist on presets 1 and 2 and a softened custom mode; on presets 3
## and 4 they are absent, not off.
func test_the_menu_rows_exist_only_where_offered() -> String:
	var comfort: ComfortWiring = Swivel.new_comfort("{\"base\": 1, \"display_name\": \"Mine\"}")
	var entry: DevMenuAccelVignette = DevMenuAccelVignette.new(comfort)
	var model: DevMenuModel = DevMenuModel.new(DevMenuSpec.load_file(), [] as Array[String])
	var kinds: Array[String] = [DevMenuSpec.KIND_ACCEL, DevMenuSpec.KIND_ACCEL_STRENGTH]
	var indexes: Array[int] = []
	for index: int in model.spec.entries.size():
		if kinds.has(str(model.spec.entries[index]["kind"])):
			indexes.append(index)
	if indexes.size() != 2:
		return "the menu file lists %d speed-change rows" % indexes.size()
	for number: int in [1, 2, 3, 4, ComfortPresetFiles.CUSTOM_NUMBER]:
		comfort.set_preset(number)
		entry.show_on(model)
		var wanted: bool = number != 3 and number != 4
		for index: int in indexes:
			if model.is_shown(index) != wanted:
				return "preset %d: row %s shown %s" % [number, model.spec.entries[index]["kind"], model.is_shown(index)]
	comfort.set_preset(3)
	entry.show_on(model)
	comfort.set_preset(1)
	entry.follow(model)
	if not model.is_shown(indexes[0]):
		return "choosing preset 1 with the menu open did not add the rows"
	return ""


func test_choosing_sets_the_switch_and_slider() -> String:
	var comfort: ComfortWiring = Swivel.new_comfort()
	comfort.set_preset(1)
	var entry: DevMenuAccelVignette = DevMenuAccelVignette.new(comfort)
	var model: DevMenuModel = DevMenuModel.new(DevMenuSpec.load_file(), [] as Array[String])
	entry.show_on(model)
	if model.value_text(DevMenuSpec.KIND_ACCEL) != "On" or model.value_text(DevMenuSpec.KIND_ACCEL_STRENGTH) != "50%":
		return "the rows open on %s and %s" % [model.value_text(DevMenuSpec.KIND_ACCEL),
			model.value_text(DevMenuSpec.KIND_ACCEL_STRENGTH)]
	if not entry.takes("accel_vignette:off") or not entry.takes("accel_strength:80"):
		return "the entry does not take its results"
	entry.choose("accel_vignette:off")
	entry.choose("accel_strength:80")
	if comfort.accel.enabled or not is_equal_approx(comfort.accel.strongest, 0.8):
		return "the choices gave %s, %s" % [comfort.accel.enabled, comfort.accel.strongest]
	entry.choose("accel_vignette:on")
	entry.choose("accel_strength:x")
	if not comfort.accel.enabled or not is_equal_approx(comfort.accel.strongest, 0.8):
		return "on and a bad value gave %s, %s" % [comfort.accel.enabled, comfort.accel.strongest]
	var wiring: VignetteWiring = VignetteWiring.new()
	var session: LocalSession = LevelStart.tunnel_session(LatestInputSource.new())
	wiring.update(comfort, session, FRAME, null)
	if wiring.accel != comfort.accel:
		return "the vignette does not show the menu's setting"
	return ""


## View only: the ship flies to the same hash with the effect off, and on at
## the lowest, the default and the highest strength, through boosts and stops.
func test_the_ship_flies_the_same_at_any_setting() -> String:
	var hashes: Array[int] = []
	var shown: Array[float] = []
	for setting: float in [0.0, AccelVignette.LOWEST, 0.5, AccelVignette.HIGHEST]:
		var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
		main.call("set_comfort_preset", 1)
		var comfort: ComfortWiring = main.get("comfort")
		comfort.accel.enabled = setting > 0.0
		comfort.accel.strongest = maxf(setting, AccelVignette.LOWEST)
		var peak: float = 0.0
		for i: int in 240:
			var values: Dictionary = ControllerSampler.idle_values()
			var forward: float = 1.0 if i < 90 else (-1.0 if i < 150 else 0.0)
			values["left_stick"] = Vector2(0.0, forward)
			main.call("apply_controls", values)
			main.call("advance_frame", FRAME)
			peak = maxf(peak, comfort.accel.shown)
		var session: LocalSession = main.get("session")
		hashes.append(session.sim.state_hash())
		shown.append(peak)
		main.free()
	for i: int in hashes.size():
		if hashes[i] != hashes[0]:
			return "setting %d flew to %d, not %d" % [i, hashes[i], hashes[0]]
	if shown[0] != 0.0 or shown[1] <= 0.0 or shown[3] <= shown[1]:
		return "the strongest shown at each setting was %s" % [shown]
	return ""
