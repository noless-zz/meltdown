class_name VignetteWiring
extends RefCounted

## Drives the comfort vignette from the ship's motion as shown (CMF-1, #931):
## each frame the active preset's vignette row (`ComfortVignette.strength`)
## gives a target, `VignetteFeel` eases the shown strength towards it, and the
## `Vignette` node under the camera displays it.
##
## Kept beside `main.gd` because it reads the session's two latest ship states;
## it only copies numbers out of them and writes nothing but the vignette's
## strength, so it never changes simulation state (ARC-3, CMF-6) and never
## moves the view (CMF-8).
##
## A snap turn is shown at once (CMF-3), so the tick that flew it is not
## motion the eye follows: its rotation counts as none, and a preset 1 snap
## never darkens the view.
##
## On presets 1 and 2 the speed-change vignette (`AccelVignette`, #1607) is
## added on top: the node shows the sum of the two, capped at full.

const NODE_PATH: NodePath = ^"Camera/Vignette"

## The easing; a rejected file is printed once and the defaults are used, so
## the vignette stays on rather than off.
var feel: VignetteFeel = load_feel(VignetteFeel.DEFAULT_FILE)
## The strength shown now, 0..1: the rotation and motion row's and the
## speed-change vignette's together.
var shown: float = 0.0
## The strength asked for this frame, 0..1, both together; for tests.
var target: float = 0.0
## The rotation and motion row's own part of `shown` and `target`.
var row_shown: float = 0.0
var row_target: float = 0.0
## The speed-change vignette; `update` takes the one the comfort wiring holds,
## whose switch and slider the menu sets.
var accel: AccelVignette = AccelVignette.new()


## Reads the feel file at `path`; a rejected one is printed and replaced by defaults.
static func load_feel(path: String) -> VignetteFeel:
	var loaded: VignetteFeel = VignetteFeel.load_file(path)
	if loaded.error != "":
		print("Meltdown: vignette feel uses defaults: %s" % loaded.error)
		return VignetteFeel.new()
	return loaded


## True when `preset` never shows a vignette (preset 4, CMF-2). Such a preset
## drops the shown strength to 0 at once instead of fading it out.
static func is_off(preset: ComfortPreset) -> bool:
	return preset == null or preset.vignette_trigger == ComfortPreset.VignetteTrigger.NEVER \
			or preset.vignette_strength <= 0.0


## The turn rate of the view, radians per second, while it is shown between
## `previous` and `current`: the rotation of that one tick, or none when the
## tick was a snap, which is shown at once rather than as a turn.
static func shown_turn_rate(previous: ShipState, current: ShipState, snapped: bool) -> float:
	if snapped:
		return 0.0
	var from: Quaternion = previous.orientation.orthonormalized().get_rotation_quaternion()
	var to: Quaternion = current.orientation.orthonormalized().get_rotation_quaternion()
	return from.angle_to(to) / ShipState.TICK_DT


## The ship's speed as shown, metres per second: interpolated between the two
## ticks `fraction` of the way, like the pose the rig follows.
static func shown_speed(previous: ShipState, current: ShipState, fraction: float) -> float:
	return lerpf(previous.velocity.length(), current.velocity.length(), clampf(fraction, 0.0, 1.0))


## Moves the shown strength on by one frame of `delta` seconds and returns it.
## One frame of `session`'s motion as shown. A session that holds still shows
## none, so its vignette eases away; a co-op game with the menu open goes on
## moving and keeps its vignette (#2699, CMF-1, CMF-9).
func advance_session(preset: ComfortPreset, session: LocalSession, snapped: bool, delta: float) -> float:
	return advance(preset, session.previous_ship(), session.current_ship(), session.interpolation_fraction,
		snapped, session.holds_still(), delta)


## A paused session shows no motion, so its vignette eases away.
func advance(preset: ComfortPreset, previous: ShipState, current: ShipState, fraction: float,
		snapped: bool, paused: bool, delta: float) -> float:
	accel.advance(preset, feel, AccelVignette.change_rate(previous, current), paused, delta)
	if is_off(preset):
		row_target = 0.0
		row_shown = 0.0
		return _join()
	row_target = 0.0 if paused else ComfortVignette.strength(preset,
		shown_turn_rate(previous, current, snapped), shown_speed(previous, current, fraction))
	row_shown = clampf(feel.step(row_shown, row_target, delta), 0.0, 1.0)
	return _join()


## Moves the shown strength on by one frame of `delta` seconds while the pilot
## walks at the home base (#1774, CMF-8): `walk` is the walk's turn in rad/s
## (none for a snap) and its speed in m/s, read by the preset's own row.
func advance_walk(preset: ComfortPreset, walk: Vector2, delta: float) -> float:
	accel.advance(preset, feel, 0.0, true, delta)  # No ship flies behind the base.
	if is_off(preset):
		row_target = 0.0
		row_shown = 0.0
		return _join()
	row_target = ComfortVignette.strength(preset, walk.x, walk.y)
	row_shown = clampf(feel.step(row_shown, row_target, delta), 0.0, 1.0)
	return _join()


## The two parts together, capped at full; sets and returns `shown`.
func _join() -> float:
	target = clampf(row_target + accel.target, 0.0, 1.0)
	shown = clampf(row_shown + accel.shown, 0.0, 1.0)
	return shown


## The frame's hook in `main.gd`, after the rig is placed: the active preset
## (custom mode included) from `comfort`, copies of the ship from `session`,
## and the strength handed to the vignette under `rig`'s camera. `walk` is the
## home base walk's motion (`HubWiring.walk_motion`); while it moves, it is the
## motion shown, as nothing flies behind the base.
func update(comfort: ComfortWiring, session: LocalSession, delta: float, rig: Node,
		walk: Vector2 = Vector2.ZERO) -> void:
	if comfort.accel != null:
		accel = comfort.accel
	if walk != Vector2.ZERO:
		advance_walk(comfort.preset, walk, delta)
	else:
		advance_session(comfort.preset, session, comfort.latest_tick_snapped, delta)
		accel.note(session.get_instance_id(), session.sim.tick)
	var node: Vignette = rig.get_node_or_null(NODE_PATH) as Vignette if rig != null else null
	if node != null:
		node.set_strength(shown)
