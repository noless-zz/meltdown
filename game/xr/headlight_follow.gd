class_name HeadlightFollow
extends RefCounted

## Tells the ship's headlight whether to follow the direction of travel and
## which way the ship is moving (#1778, part 2 of #1717; CMB-5, CMF-1, CMF-6,
## ARC-3, MP-2).
##
## The comfort preset decides whether the beam may leave the nose
## (`ComfortPreset.headlight_follow`: preset 1, or the custom file), and the
## light itself lives in the view layer, which may not read comfort settings.
## So this layer hands it both: the switch, and the ship's velocity turned into
## the ship's own axes. It reads a copy of the ship's state and writes only to
## the light; the ship flies the same whatever the beam does.


## True when `preset` lets the beam follow the direction of travel.
static func allowed(preset: ComfortPreset) -> bool:
	return preset != null and preset.headlight_follow


## `velocity`, a world-space velocity, in the axes of a ship turned by `orientation`.
static func in_ship_axes(orientation: Basis, velocity: Vector3) -> Vector3:
	return orientation.orthonormalized().inverse() * velocity


## Hands the headlight under `rig`, if any, this frame's switch from `preset`
## and travel from `ship`, and shows whether the ship's headlight is on
## (#1602). A missing rig, lamp or ship changes nothing.
static func feed(rig: Node, preset: ComfortPreset, ship: ShipState) -> void:
	if rig == null or ship == null:
		return
	var lamp: Headlight = rig.get_node_or_null(Headlight.NODE_NAME) as Headlight
	if lamp == null:
		return
	lamp.follow_travel = allowed(preset)
	lamp.travel = in_ship_axes(ship.orientation, ship.velocity)
	lamp.show_switch(ship.headlight_on)
