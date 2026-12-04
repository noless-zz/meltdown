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
## Arriving, the stations' pictures are built over the fade's frames (#1567):
## while they are, the room's cover cannot clear (`advance`'s `held`). It never
## stops or goes back either (CMF-8): it follows the fade, and once it would
## pass what is left of the cover it eases towards clear instead, by
## `HOLD_SECONDS`, so it still lightens every frame. A hop between stations
## (#1772, `HubHop`) hands its own cover in through `cover`, shown on the same quad.

const ROOM_OVERLAY_NAME: String = "HubFadeOverlay"
## How quickly a held arrival cover eases towards clear: it keeps exp(-t / HOLD_SECONDS) of itself after t seconds.
const HOLD_SECONDS: float = 0.15

var fade: LaunchFade = LaunchFade.load_file()
## The quad that fades the room, on the room's layer only; null in tests without a camera.
var room_overlay: FadeOverlay = null
## The scene's own fade quad, whose colour the launch sets; null without one.
var view_overlay: FadeOverlay = null
## The launch sound at the cradle ship; null when the room has no ship.
var sound: LaunchSound = null

var _ship: ShipModel = null
## The least the cover shows this frame, 0..1: the arrival's, held while the base is built.
var _floor: float = 0.0
## A hop's cover over the room this frame, 0..1, set before `advance` (#1772).
var cover: float = 0.0


## Hangs the room's fade quad on `camera` and the sound on `room`'s ship.
## Either may be null. Calling it again adds nothing.
func attach(camera: Node3D, room: HubRoom) -> void:
	if camera != null and room_overlay == null:
		view_overlay = camera.get_node_or_null(FadeOverlay.NODE_NAME) as FadeOverlay
		room_overlay = FadeOverlay.new()
		room_overlay.name = ROOM_OVERLAY_NAME
		room_overlay.layers = HubRoom.LAYER_BIT
		camera.add_child(room_overlay)
	if room != null and room.ship() != null and _ship == null:
		_ship = room.ship()
		sound = LaunchSound.new()
		_ship.add_child(sound)
	_show()


## The pilot arrives at the base: the engine is at idle and the room fades in.
func arrive() -> void:
	fade.start_fade_in()
	_floor = fade.alpha()
	_show()


## Starts the launch: the glow and the sound, then the fade out. False while
## one is already under way.
func start() -> bool:
	if not fade.start_launch():
		return false
	_floor = 0.0
	if sound != null:
		sound.sound()
	_show()
	return true


## After a resume, which leaves at once: the mine fades in.
func left() -> void:
	fade.start_fade_in()
	_floor = 0.0
	_show()


## Runs the fade by `seconds`. True on the frame the launch is due: the view
## is fully dark and the fade in begins. While `held` (the base's pictures are
## still being built), the arrival's cover lightens but does not clear.
func advance(seconds: float, held: bool = false) -> bool:
	var due: bool = fade.advance(seconds)
	if seconds > 0.0 and _floor > 0.0:
		var followed: float = _floor - seconds / fade.fade_in_seconds
		_floor = maxf(followed, _floor * exp(-seconds / HOLD_SECONDS)) if held else maxf(followed, 0.0)
	_show()
	return due


func is_launching() -> bool:
	return fade.is_launching()


## The fade's opacity this frame, 0..1.
func alpha() -> float:
	return maxf(maxf(fade.alpha(), _floor), cover)


## Whether the arrival's cover is being held above the fade's own.
func holding() -> bool:
	return _floor > fade.alpha()


## The cradle ship's engine and both quads, from the fade's state.
func _show() -> void:
	if _ship != null:
		_ship.set_thrust(fade.glow())
	var shown: float = alpha()
	if room_overlay != null:
		room_overlay.set_color(fade.color)
		room_overlay.set_alpha(shown)
	if view_overlay != null:
		# The other fades are black; the launch's colour shows only while it fades.
		view_overlay.set_color(fade.color if shown > 0.0 else Color.BLACK)
