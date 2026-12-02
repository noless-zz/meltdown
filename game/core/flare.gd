class_name Flare
extends RefCounted

## A flare stuck to a wall and burning (#1603, CMB-5, LGT-1). A flare shot
## (`WeaponDef.is_flare`) flies as a projectile and damages nothing; where it
## first meets a wall or solid debris it stops and becomes one of these in
## `Sim.flares`, and burns for its weapon's `light_seconds`. Plain simulation
## state, hashed with the run (ARC-2, MP-2); the view reads it to place a
## light through the light budget (`FlareLights`, GFX-4).

var position: Vector3 = Vector3.ZERO
## Ticks it still burns; it is removed when this reaches zero.
var ticks_left: int = 0
## Ticks it burns in all, so the view can tell how far it has burnt down.
var light_ticks: int = 0
## Index in `Sim.ships` of the ship that launched it.
var owner_index: int = 0


func _init(p_position: Vector3 = Vector3.ZERO, p_light_ticks: int = 0, p_owner_index: int = 0) -> void:
	position = p_position
	light_ticks = p_light_ticks
	ticks_left = p_light_ticks
	owner_index = p_owner_index


## The flare a flare shot `projectile` becomes where it stopped.
static func stuck(projectile: Projectile) -> Flare:
	return Flare.new(projectile.position, projectile.light_ticks, projectile.owner_index)


## Burns every flare of `sim` one tick and removes those burnt out. Called by
## `Sim.step` before projectiles move, so a flare that sticks on a tick burns
## its full `light_ticks` from the next one.
static func burn(sim: Sim) -> void:
	if sim.flares.is_empty():
		return
	var kept: Array[Flare] = []
	for flare: Flare in sim.flares:
		flare.ticks_left -= 1
		if flare.ticks_left > 0:
			kept.append(flare)
	sim.flares = kept


## Fraction of its burn left, 1 when it has just stuck, towards 0 as it burns out.
func burn_left() -> float:
	return float(ticks_left) / float(maxi(light_ticks, 1))


func state_hash() -> int:
	return hash([position, ticks_left, light_ticks, owner_index])
