class_name HubLaunch
extends RefCounted

## What the pilot sees and hears leaving the home base and coming back to it
## (#1396, CRW-2, CMF-1, CMF-3, CMF-8, AUD-1): the `LaunchFade` look shown on
## the room. Choosing Launch raises the cradle ship's engine glow with a rising
## launch sound, then fades the room out to the look's colour; the hub's
## unchanged launch runs on the frame the colour is full, so the level loads
## behind it, and the mine fades in. Arriving at the base fades the room in.
##
## The room is drawn on its own render layer, so it gets a fade quad of its own
## on that layer (`room_overlay`); the scene's quad (`view_overlay`) darkens the
## mine, and the hub hands it the fade's opacity through `HubWiring.alpha`.
## Nothing here moves the camera or the room, and nothing reads or writes the
## simulation (ARC-3, MP-2). It sits beside `main.gd` with `HubWiring`, which
## drives it.
##
## Arriving, the stations' pictures are built over the following frames
## (#1567). The pilot must not see them being stepped through (#1826), so
## while they are (`advance`'s `held`) the room's cover stays full, a steady
## cover, and the docking scene (`DockScene`, under the camera's parent) plays
## in front of it for at least its `min_seconds`. Then the cover clears over
## the fade's `fade_in_seconds` and the scene fades out with it (CMF-8). On a
## still preset the scene is seen from a still camera (CMF-3); the preset only
## picks that, and nothing moves the camera (ARC-3). Without a camera there is
## no scene and only the walk holds the cover. A hop between stations
## (#1772, `HubHop`) hands its own cover in through `cover`, shown on the same quad.
##
## Between the glow and the fade the launch shows the hangar iris opening onto
## the mine (#2364, RUN-3): `ExitIrisLaunch`, stood at the pilot's head as he
## presses Launch and still from then on, comes up over the room as the room
## goes under its cover, its blades open, and it fades into the colour. On
## every preset it is the same still view; nothing moves the camera (CMF-3,
## CMF-8), and the launch that runs once dark is the same (ARC-3).

const ROOM_OVERLAY_NAME: String = "HubFadeOverlay"

var fade: LaunchFade = LaunchFade.load_file()
## The quad that fades the room, on the room's layer only; null in tests without a camera.
var room_overlay: FadeOverlay = null
## The scene's own fade quad, whose colour the launch sets; null without one.
var view_overlay: FadeOverlay = null
## The launch sound at the cradle ship; null when the room has no ship.
var sound: LaunchSound = null
## The docking scene shown while the base is made ready (#1826); null without a camera and room.
var dock: DockScene = null
## The still view of the hangar iris opening at launch (#2364); null without a camera.
var iris_view: ExitIrisLaunch = null

var _ship: ShipModel = null
var _camera: Node3D = null
## The least the cover shows this frame, 0..1: the arrival's, held while the base is built.
var _floor: float = 0.0
## A hop's cover over the room this frame, 0..1, set before `advance` (#1772).
var cover: float = 0.0


## The run a launch from the hub flies: a new one after a suspend, otherwise
## the run the hub opened on, through the hangar door's first mine `mine`.
static func start_run(run: RunWiring, mine: HubFirstMine) -> void:
	if not run.active():
		run.start_new()
	else:
		hand_first(run, mine)


## Hands the hangar door's first-mine pick `mine` (#1920) to `run`'s start, the
## entry point of #1837: the run the hub opened on, still at its first level
## and offering the same three, starts again on its own seed through the pick,
## or through none, which takes the seeded shaft; counted once. Nothing else.
static func hand_first(run: RunWiring, mine: HubFirstMine) -> void:
	if run == null or not run.active() or mine == null or not mine.can_pick():
		return
	if run.state.level_index != 0 or run.state.first_offer() != mine.offer:
		return
	run.start(run.state.plan.run_seed, mine.pick, false)
	# The log names the shaft flown and how it was chosen (#2546).
	print("Meltdown: launch flies first mine %s (%s)" % [run.state.first_shaft(), "picked" if mine.pick != "" else "seed"])


## Hangs the room's fade quad on `camera` and the sound on `room`'s ship.
## Either may be null. Calling it again adds nothing.
func attach(camera: Node3D, room: HubRoom) -> void:
	if camera != null and room_overlay == null:
		view_overlay = camera.get_node_or_null(FadeOverlay.NODE_NAME) as FadeOverlay
		room_overlay = FadeOverlay.new()
		room_overlay.name = ROOM_OVERLAY_NAME
		room_overlay.layers = HubRoom.LAYER_BIT
		camera.add_child(room_overlay)
		_camera = camera
	if _camera != null and room != null and dock == null and _camera.get_parent() != null:
		dock = DockScene.new()
		_camera.get_parent().add_child(dock)
		iris_view = ExitIrisLaunch.new({}, HubRoom.LAYER_BIT)
		_camera.get_parent().add_child(iris_view)
	if room != null and room.ship() != null and _ship == null:
		_ship = room.ship()
		sound = LaunchSound.new()
		_ship.add_child(sound)
	_show()


## The pilot arrives at the base: the engine is at idle, the docking scene
## plays as comfort preset `preset` allows, and the room fades in once ready.
func arrive(preset: int = 1) -> void:
	fade.start_fade_in()
	_floor = fade.alpha()
	if dock != null:
		dock.start(preset, _camera.transform)
	_show()


## Starts the launch: the glow and the sound, then the fade out. False while
## one is already under way.
func start() -> bool:
	if not fade.start_launch():
		return false
	_floor = 0.0
	_end_dock()
	if iris_view != null:
		iris_view.start(_camera.transform)
	if sound != null:
		sound.sound()
	_show()
	return true


## After a resume, which leaves at once: the mine fades in.
func left() -> void:
	fade.start_fade_in()
	_floor = 0.0
	_end_dock()
	_show()


## Runs the fade by `seconds`. True on the frame the launch is due: the view
## is fully dark and the fade in begins. While `held` (the base's pictures are
## still being built) or the docking scene has not played its least time, the
## arrival's cover stays full; after, it clears over `fade_in_seconds`.
func advance(seconds: float, held: bool = false) -> bool:
	var due: bool = fade.advance(seconds)
	if docking():
		dock.advance(seconds)
		held = held or not dock.motion.done(held)
	if seconds > 0.0 and _floor > 0.0 and not held:
		_floor = maxf(_floor - seconds / fade.fade_in_seconds, 0.0)
	if docking() and _floor <= 0.0:
		_end_dock()
	_show()
	return due


func is_launching() -> bool:
	return fade.is_launching()


## The fade's opacity this frame, 0..1.
func alpha() -> float:
	return maxf(maxf(fade.cover(), _floor), cover)


## Whether the arrival's cover is being held above the fade's own.
func holding() -> bool:
	return _floor > fade.alpha() or (docking() and _floor > 0.0)


## Whether the docking scene is playing (#1826).
func docking() -> bool:
	return dock != null and dock.playing()


func _end_dock() -> void:
	if dock != null:
		dock.finish()


## The cradle ship's engine and both quads, from the fade's state.
func _show() -> void:
	if _ship != null:
		_ship.set_thrust(fade.glow())
	var shown: float = alpha()
	if docking():
		dock.show_at(_floor)  # Fades out as the room fades in.
	if iris_view != null:
		iris_view.show_at(fade.iris(), fade.scene_alpha())
	if room_overlay != null:
		room_overlay.set_color(fade.color)
		room_overlay.set_alpha(shown)
	if view_overlay != null:
		# The other fades are black; the launch's colour shows only while it fades.
		view_overlay.set_color(fade.color if shown > 0.0 else Color.BLACK)
