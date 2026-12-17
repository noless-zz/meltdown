class_name AcceptanceRockSoften
extends RefCounted

## A step's `rock_soften` (#2274, CMF-1, CMF-6, GFX-6, DEV-6): fly the step with
## the dev menu's rock soften test on, so its screenshots show fast flight with
## rock grain softened towards the edges of the view, for the owner to compare
## with the same flight off in the headset. The switch is set in memory only;
## when the step ends it is put back as the scene had it. View only: the step's
## pinned hash shows the simulation is untouched (ARC-3).
##
## In a suite: `"rock_soften": true`, with a replay.
##
## The sums the `rock_soften` check (`checks/rock_soften_check.gd`, #2517)
## judges its picture pair by live here too, so a unit test can drive them
## without a display.

const KEY: String = "rock_soften"

## What the scene showed in place of the test tunnel when the step began, or
## "" when the tunnel was already drawn (#2587).
var drew_tunnel_over: String = ""

## The switch before the step.
var _before: bool = false


## Reads `rock_soften` from a step's JSON into `step`; "" or the problem, with
## the field named.
static func parse_step(data: Dictionary, field: String, step: AcceptanceStep) -> String:
	if not data.has(KEY):
		return ""
	var where: String = "%s.%s" % [field, KEY]
	if typeof(data[KEY]) != TYPE_BOOL:
		return "%s: must be true or false" % where
	if step.replay_path == "":
		return "%s: only used with a replay, which the step does not list" % where
	step.rock_soften = data[KEY]
	return ""


## Turns the switch on for `step`, or returns null when the step does not ask.
## The step flies a test tunnel replay, so `main` draws the test tunnel for it
## (#2587): in the headset's `nightly` run the step before, `launch_fade`, flies
## a seed level, whose drawing replaced the tunnel, and the check then found no
## wall to judge. Only the drawing changes, as a restart onto the tunnel does
## (`LevelSwitch.show_tunnel`); the session is the replay's (MP-2).
static func apply(step: AcceptanceStep, main: Node = null) -> AcceptanceRockSoften:
	if not step.rock_soften:
		return null
	var held: AcceptanceRockSoften = AcceptanceRockSoften.new()
	held._before = WallDetailFade.rock_soften_on
	WallDetailFade.rock_soften_on = true
	held.drew_tunnel_over = draw_tunnel(main)
	return held


## Draws the test tunnel in `main` when it shows something else. Returns what
## it showed instead, for the log, or "" when the tunnel was already there.
static func draw_tunnel(main: Node) -> String:
	var world: Node3D = main as Node3D
	if world == null or world.get_node_or_null(LevelSwitch.TUNNEL_NODE) != null:
		return ""
	var shown: String = LevelSwitch.shown(world)
	LevelSwitch.show_tunnel(world, LevelStart.TUNNEL_OFFSET)
	print("%s: rock_soften: drew the test tunnel in place of %s" % [AcceptanceRunner.LOG_PREFIX, shown])
	return shown


## When the step ends: the switch as it was before.
func restore() -> void:
	WallDetailFade.rock_soften_on = _before


## The fastest ship 0 flies in `replay`, metres a second, or -1.0 when it
## cannot start. The view rides with the ship, so this is the fastest the
## view can see the walls go by (#2517: the step's first pictures were taken
## at under 1 m/s, where the soften is 0 by design).
static func peak_speed(replay: Replay) -> float:
	if replay == null:
		return -1.0
	var frames: Array[Array] = replay.frames
	replay.frames = []
	var sim: Sim = replay.run()
	replay.frames = frames
	if sim == null or sim.ships.is_empty():
		return -1.0
	var peak: float = 0.0
	for frame: Array in frames:
		var inputs: Array[ShipInput] = []
		inputs.assign(frame)
		sim.step(inputs)
		peak = maxf(peak, sim.ships[0].velocity.length())
	return peak


## The veins' mean brightness in two pictures of one view, each drawn with
## and without the veins: {"pixels", "off", "on"}. A vein pixel is one whose
## luminance the veins raise by more than `threshold` in the off picture;
## both means are over those same pixels, so they compare like with like.
## The veins glow by themselves, so the brightness they add is theirs alone.
static func vein_glow(off: Image, off_plain: Image, on: Image, on_plain: Image, threshold: float) -> Dictionary:
	var size: Vector2i = off.get_size()
	var pixels: int = 0
	var off_sum: float = 0.0
	var on_sum: float = 0.0
	for other: Image in [off_plain, on, on_plain]:
		if other.get_size() != size:
			return {"pixels": 0, "off": 0.0, "on": 0.0}
	for y: int in size.y:
		for x: int in size.x:
			var off_glow: float = off.get_pixel(x, y).get_luminance() - off_plain.get_pixel(x, y).get_luminance()
			if off_glow <= threshold:
				continue
			pixels += 1
			off_sum += off_glow
			on_sum += maxf(on.get_pixel(x, y).get_luminance() - on_plain.get_pixel(x, y).get_luminance(), 0.0)
	if pixels == 0:
		return {"pixels": 0, "off": 0.0, "on": 0.0}
	return {"pixels": pixels, "off": off_sum / pixels, "on": on_sum / pixels}
