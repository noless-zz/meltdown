class_name CoopAwayWiring
extends RefCounted

## Taking the headset off in a co-op game (#2394, PLT-7, #2308). The headset's
## focus events (`main.gd`'s `on_session_visible` and `on_session_focussed`)
## come here first: in a co-op game the session does not pause, since the
## shared game cannot wait for one player. The game's `HeadsetAway` gives this
## player's ship neutral input instead, the safe overlay (`AwayOverlay`)
## shows when the headset goes back on, and the head message tells the others,
## who see the pilot marked "Headset off". Solo play still pauses.
##
## Each frame it also sends where this player looks (#2305), read from the
## camera in the ship's frame, since the away flag rides with the head. It
## reads view nodes and writes no simulation state (MP-2, ARC-3).
##
## It also keeps the other thing a co-op pilot may have to be told: that
## nothing comes from the host just now (`HostWaitSign`, #2930), or that the
## level still waits for its players (`CoopStartSign`, #3010), on the same sign.

var overlay: AwayOverlay = null
var wait_sign: HostWaitSign = null
var start_sign: CoopStartSign = CoopStartSign.new()
## The scene's clock in milliseconds; tests set their own.
var clock: Callable = Time.get_ticks_msec
var _camera: Node3D = null


## Puts the overlay under the rig's camera and the sign under the rig, both hidden.
func attach(rig: Node3D) -> void:
	_camera = rig.get_node_or_null("Camera") as Node3D if rig != null else null
	overlay = AwayOverlay.new()
	if _camera != null:
		_camera.add_child(overlay)
	wait_sign = HostWaitSign.new()
	if rig != null:
		rig.add_child(wait_sign)


## Focus was lost. Returns true when `session` flies a co-op game, which
## goes on with this player away; false, and nothing done, for solo play.
func lose_focus(session: LocalSession) -> bool:
	var away: HeadsetAway = _away_of(session)
	if away == null:
		return false
	away.lose_focus()
	return true


## Focus is back; the co-op ship takes the player's input again.
func regain_focus(session: LocalSession) -> void:
	var away: HeadsetAway = _away_of(session)
	if away != null:
		away.regain_focus()


## Once a frame: the overlay as the game's away state says, this player's look
## and away flag on the head messages, and the sign at `cockpit`, the eye point
## in the rig's space, while `flight`, the co-op level flown, waits for its host or its players.
func update(session: LocalSession, flight: CoopFlight = null, cockpit: Transform3D = Transform3D.IDENTITY) -> void:
	if wait_sign != null:
		var start_words: String = start_sign.words(flight, clock.call())
		var host_words: String = flight.waiting_words() if flight != null else ""
		wait_sign.show_words(host_words if host_words != "" else start_words, cockpit)
	var away: HeadsetAway = _away_of(session)
	if overlay != null:
		overlay.show_away(away != null and away.shows_overlay())
	if away == null or session.hosted.client == null:
		return
	var heads: NetHeads = session.hosted.client.heads
	if not heads.source.is_valid() and _camera != null:
		heads.source = look.bind(session)


## Where this player looks in the ship's frame (forward is -Z).
func look(session: LocalSession) -> Vector3:
	if _camera == null or not is_instance_valid(_camera) or not _camera.is_inside_tree():
		return Vector3.FORWARD
	var forward: Vector3 = -_camera.global_basis.z
	var local: Vector3 = session.current_ship().orientation.inverse() * forward
	return local.normalized() if local.length_squared() > 0.0 else Vector3.FORWARD


static func _away_of(session: LocalSession) -> HeadsetAway:
	if session == null or session.hosted == null:
		return null
	return session.hosted.away
