class_name HeadListener
extends AudioListener3D

## The ears of the player: an explicit listener on the tracked head camera (AUD-1, #1623).
##
## Godot falls back to the current camera when no listener is set, which would
## also follow the head, but only by default: a camera made current elsewhere
## (a preview, a spectator view) would take the sound with it and nothing would
## notice. An explicit listener, made current, keeps every `AudioStreamPlayer3D`
## cue heard from the head in flight and at the home base, which draws through
## the same camera (`HubRoom.show_for`). View only: it reads no simulation state.
##
## While a pilot who is out watches a teammate, the ears are at that ship (#3200,
## `hear_from`). The one listener moves there and stays current throughout.

const NODE_NAME: String = "HeadListener"


func _init() -> void:
	name = NODE_NAME


## Puts a listener on `camera` (once) and makes it current. Outside the tree the
## listener remembers it is current and takes over when it enters. Returns the
## listener, or null when there is no camera.
static func attach_to(camera: Node3D) -> HeadListener:
	if camera == null:
		return null
	var listener: HeadListener = on(camera)
	if listener == null:
		listener = HeadListener.new()
		camera.add_child(listener)
	listener.make_current()
	return listener


## The listener on `camera`, or null.
static func on(camera: Node3D) -> HeadListener:
	if camera == null:
		return null
	return camera.get_node_or_null(NODE_NAME) as HeadListener


## Puts the ears at `place` in the scene, whatever the head does.
func hear_from(place: Transform3D) -> void:
	top_level = true
	transform = place


## Puts the ears back on the head; nothing when they are there.
func hear_from_head() -> void:
	if not top_level:
		return
	top_level = false
	transform = Transform3D.IDENTITY
