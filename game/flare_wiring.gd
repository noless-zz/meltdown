class_name FlareWiring
extends RefCounted

## Joins the session's burning flares to the `FlareView` in the world (#1603,
## CMB-5, LGT-1). It sits beside `main.gd`, like `CombatWiring`, because it
## reads the `net/` session, which `view/` may not depend on; it hangs off
## `MeltdownWiring` so that `main.gd` need not grow. It reads only copies of
## each flare's position and burn left, so nothing here writes simulation
## state (MP-2).

## The flares, under the world node once `attach` has run, null before.
var view: FlareView = null


## Puts the view under `world`, the node whose space is the simulation's.
## Calling it again adds nothing.
func attach(world: Node3D) -> void:
	if view != null or world == null:
		return
	view = FlareView.new()
	world.add_child(view)


## Once per frame, after the ticks: shows the session's flares as they burn now.
func update(session: LocalSession) -> void:
	if view == null or session == null:
		return
	var burning: Array = burning_flares(session.sim)
	view.show_flares(burning[0], burning[1])


## Where each of `sim`'s flares burns and the seconds it has left, as
## `[Array[Vector3], Array[float]]`, in the simulation's order.
static func burning_flares(sim: Sim) -> Array:
	var positions: Array[Vector3] = []
	var seconds: Array[float] = []
	for flare: Flare in sim.flares:
		positions.append(flare.position)
		seconds.append(float(flare.ticks_left) / float(ShipState.TICK_RATE))
	return [positions, seconds]
