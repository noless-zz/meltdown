class_name CombatSights
extends RefCounted

## The two sights in front of the ship: the ring where the primaries point
## (#923, #1211) and the secondaries' own on the nose (#3157, CMB-6). Split
## from `CombatWiring`, which feeds it once a frame, to keep that file under the
## line limit. Hands the view session copies and writes nothing (MP-2).

## Where the guns point, on every preset, once `attach` has run.
var aim_reticle: AimReticle = null
## Where the secondaries go, once `attach` has run.
var secondary_sight: SecondarySight = null


func attach(world: Node3D) -> void:
	aim_reticle = AimReticle.new()
	world.add_child(aim_reticle)
	secondary_sight = SecondarySight.new()
	world.add_child(secondary_sight)


## Shows both for the local ship of `session` drawn at `pose`. The secondaries'
## sight shows only where the ring does, and stands on a teammate in the way
## when friendly fire is on (#3212), unless only flares are left to fire (#3339).
func feed(session: LocalSession, pose: Transform3D) -> void:
	var ship: ShipState = session.current_ship()
	aim_reticle.show_aim(pose, ship.gun_direction, session.current_robots(), CombatReadouts.weapon_range(ship))
	secondary_sight.show_sight(pose, ship, session.sim, session.current_robots(), aim_reticle.visible,
		SecondarySightLine.teammates_in_play(session.sim, session.previous_others(), session.current_others(),
			session.interpolation_fraction))
