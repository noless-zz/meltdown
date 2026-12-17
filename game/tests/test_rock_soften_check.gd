extends RefCounted

## The m6 `rock_soften` step and its check (#2517, CMF-1, CMF-6, ARC-3, DEV-6).
## The owner could not tell the Rock soften test on from off. The step's
## pictures had been taken at under 1 m/s, where the soften is 0 by design,
## and at speed the middle of the view, where the only veins still drawn are,
## kept 0.8 of their glow. These pin what the step judges and that the switch
## reaches a wall material's uniforms strongly enough to judge.

const SUITE_PATH: String = "res://acceptance/suites/m6.json"
const CHECK: GDScript = preload("res://acceptance/checks/rock_soften_check.gd")
const REPLAY: String = "res://acceptance/replays/m1_afterburner.replay"
const AFTERBURNER_HASH: int = 319791679
const THEME_FILE: String = "res://view/level_wall_material.json"


static func _step() -> AcceptanceStep:
	for found: AcceptanceStep in AcceptanceSuite.load_file(SUITE_PATH).steps:
		if found.id == CHECK.CHECK:
			return found
	return null


static func _material() -> ShaderMaterial:
	var theme: Dictionary = LevelWallMaterial.load_theme("", THEME_FILE)
	return LevelLookMaterials.wall_material(LevelLook.FALLBACK, LevelLook.FALLBACK["wall_color"], theme)


func test_the_step_judges_the_pair_with_the_switch_on() -> String:
	if not AcceptanceCheckFiles.judges().has(CHECK.CHECK):
		return "no check file judges %s: %s" % [CHECK.CHECK, AcceptanceCheckFiles.problem()]
	var step: AcceptanceStep = _step()
	if step == null:
		return "m6 has no rock_soften step"
	if not step.rock_soften or not step.has_check(CHECK.CHECK):
		return "the step flies with the switch %s and checks %s" % [step.rock_soften, step.checks]
	if step.replay_path != REPLAY or step.expected_hash != AFTERBURNER_HASH:
		return "the step flies %s expecting %d" % [step.replay_path, step.expected_hash]
	return ""


func test_the_data_asks_for_half_or_less_at_a_speed_the_replay_reaches() -> String:
	var data: Variant = CHECK.load_data()
	if data is String:
		return data
	if float(data["max_vein_share"]) > 0.5:
		return "the limit is %s of off, more than half" % data["max_vein_share"]
	var theme: Dictionary = LevelWallMaterial.load_theme("", THEME_FILE)
	var full: float = float(theme["fine_fade_start_mps"]) + float(theme["fine_fade_span_mps"])
	if float(data["speed_mps"]) < full:
		return "%s m/s is under the %s m/s where the soften is full" % [data["speed_mps"], full]
	var peak: float = AcceptanceRockSoften.peak_speed(Replay.load_file(REPLAY))
	if peak < float(data["speed_mps"]):
		return "the replay's fastest is %s m/s, under %s" % [peak, data["speed_mps"]]
	return ""


## The step's live screenshot is taken in the boost, not at rest.
func test_the_live_screenshot_is_at_speed() -> String:
	var step: AcceptanceStep = _step()
	if step == null or step.screenshot_ticks.is_empty():
		return "the step takes no screenshot"
	var replay: Replay = Replay.load_file(REPLAY)
	var frames: Array[Array] = replay.frames
	replay.frames = []
	var sim: Sim = replay.run()
	var speeds: Array[float] = []
	for frame: Array in frames:
		var inputs: Array[ShipInput] = []
		inputs.assign(frame)
		sim.step(inputs)
		speeds.append(sim.ships[0].velocity.length())
	var theme: Dictionary = LevelWallMaterial.load_theme("", THEME_FILE)
	for tick: int in step.screenshot_ticks:
		var speed: float = speeds[clampi(tick - 1, 0, speeds.size() - 1)]
		if speed < float(theme["fine_fade_start_mps"]):
			return "tick %d is flown at %.2f m/s, before the soften starts" % [tick, speed]
	return ""


## AC2: the switch, through the per-frame path, changes the material's
## uniform, and at speed the middle of the view keeps under half the veins.
func test_the_switch_reaches_the_material_and_halves_the_middle() -> String:
	var was: bool = WallDetailFade.rock_soften_on
	var material: ShaderMaterial = _material()
	WallDetailFade.rock_soften_on = false
	WallDetailFade.ease_material(material, 25.0, CHECK.SETTLE_S)
	var off: Variant = material.get_shader_parameter(WallDetailFade.ROCK_PARAMETER)
	WallDetailFade.rock_soften_on = true
	WallDetailFade.ease_material(material, 25.0, CHECK.SETTLE_S)
	var on: float = float(material.get_shader_parameter(WallDetailFade.ROCK_PARAMETER))
	WallDetailFade.rock_soften_on = was
	if off not in [null, 0.0]:
		return "off left the soften at %s" % off
	if on < WallDetailFade.ROCK_MOST - 0.01:
		return "on, at 25 m/s, the soften is %s" % on
	var middle: float = WallDetailFade.rock_detail(on, 0.0, false)
	if middle > 0.5:
		return "the middle of the view keeps %s of the veins" % middle
	return ""


func _flat(luminance: float, size: Vector2i) -> Image:
	var image: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(luminance, luminance, luminance))
	return image


func test_vein_glow_is_the_brightness_the_veins_add() -> String:
	var size: Vector2i = Vector2i(4, 2)
	var plain: Image = _flat(0.2, size)
	var off: Image = _flat(0.2, size)
	var on: Image = _flat(0.2, size)
	off.set_pixel(1, 0, Color(0.6, 0.6, 0.6))
	off.set_pixel(2, 1, Color(0.4, 0.4, 0.4))
	on.set_pixel(1, 0, Color(0.3, 0.3, 0.3))
	on.set_pixel(3, 1, Color(0.9, 0.9, 0.9))  # Not a vein when off: not counted.
	var glow: Dictionary = AcceptanceRockSoften.vein_glow(off, plain, on, plain, 0.01)
	if int(glow["pixels"]) != 2:
		return "counted %d vein pixels, not 2" % glow["pixels"]
	if absf(float(glow["off"]) - 0.3) > 0.01 or absf(float(glow["on"]) - 0.05) > 0.01:
		return "off %s and on %s, not 0.3 and 0.05" % [glow["off"], glow["on"]]
	var none: Dictionary = AcceptanceRockSoften.vein_glow(plain, plain, plain, plain, 0.01)
	if int(none["pixels"]) != 0:
		return "a picture with no veins counted %d" % none["pixels"]
	return ""


func test_bad_data_is_named() -> String:
	var path: String = "user://rock_soften_bad.json"
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{\"speed_mps\": 25.0, \"max_vein_share\": 0.5}")
	file.close()
	var got: Variant = CHECK.load_data(path)
	DirAccess.remove_absolute(path)
	if not got is String or not (got as String).contains("vein_threshold"):
		return "missing vein_threshold gave %s" % [got]
	return ""
