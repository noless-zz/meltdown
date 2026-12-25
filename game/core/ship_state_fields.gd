class_name ShipStateFields
extends RefCounted

## The constants and fields of `ShipState`, moved here unchanged (#2120) so
## that `ship_state.gd` holds the tick, damage and hash logic and stays under
## the line limit as the hold (LOT-4) and co-op state (M5) grow. Kept in one
## file, in their old order, because snapshots copy script variables in
## property-list order and the weapon setters rely on `weapons` coming first.
## `ShipState` extends this, so every name still reads as `ShipState.X`.

const TICK_RATE: int = 60
const TICK_DT: float = 1.0 / TICK_RATE

var position: Vector3 = Vector3.ZERO
var velocity: Vector3 = Vector3.ZERO
var orientation: Basis = Basis.IDENTITY

var max_speed: float = 20.0
var acceleration: float = 40.0
var damping: float = 2.0

## Afterburner (FLT-2). Energy is in abstract units; rates are per second and
## applied per tick. With these values a full pool lasts four seconds of boost
## and refills from empty in eight.
var max_energy: float = 100.0
var energy: float = 100.0
var afterburner_max_speed: float = 35.0
var afterburner_acceleration: float = 80.0
var afterburner_drain: float = 25.0
var energy_recharge: float = 12.5
## Once the pool runs dry the afterburner stays off until energy is back at
## this level. Without it, a held button would flick the boost on and off
## every tick as each tick's recharge was spent at once.
var afterburner_restart_energy: float = 25.0
## True from the tick the pool ran dry until it reaches the restart level.
var afterburner_locked: bool = false
## Whether the afterburner boosted on the last tick. Derived from the tick's
## input and the energy pool, so it is not hashed; `Sim` compares it across
## ticks to report the afterburner starting and stopping.
var afterburner_active: bool = false

## Hull and wall bounces (FLT-3). Hull is in abstract points; collision
## damage is permanent for the run (CMB-2). With these values a head-on hit at
## full normal speed (20 m/s) costs 10 points: minor, as FLT-3 asks.
var max_hull: float = 100.0
var hull: float = 100.0
## Radius of the ship's collision sphere, in metres.
var radius: float = 1.0
## Fraction of the speed into a wall that is kept, reversed, by the bounce.
## Unitless, 0..1. Values below MIN_WALL_RESTITUTION are raised to it so that
## a bounce never stops the ship dead (FLT-3).
var wall_restitution: float = 0.5
## Hull points lost per metre per second of impact speed into the wall.
var wall_damage_per_speed: float = 0.5
## Impact speed into the wall, in metres per second, below which a bounce
## deals no damage: scraping along a wall is not punished.
var wall_damage_min_speed: float = 4.0

## Shields (CMB-2). Shield is in the same abstract points as hull and takes
## every hit first; unlike hull it recharges from the energy pool. With these
## values an empty shield refills in ten seconds and costs half the pool.
var max_shield: float = 50.0
var shield: float = 50.0
## Shield points regained per second while below `max_shield` and energy is
## available.
var shield_recharge: float = 5.0
## Energy units spent per shield point regained.
var shield_energy_cost: float = 1.0

## Weapon slots and their fire intervals (CMB-1, #1817); see `ShipWeapons`.
## Assigning one takes a holder of its arrays, so a snapshot made by copying
## fields never writes into the simulation's own holder (MP-2).
var weapons: ShipWeapons = ShipWeapons.new():
	set(value):
		weapons = ShipWeapons.sharing(value)
## The slots under their old names, so callers did not change with the split.
var primary_slots: Array[WeaponDef]:
	get: return weapons.primary_slots
	set(value): weapons.primary_slots = value
var secondary_slots: Array[WeaponDef]:
	get: return weapons.secondary_slots
	set(value): weapons.secondary_slots = value
var primary_ids: Array[String]:
	get: return weapons.primary_ids
	set(value): weapons.primary_ids = value
var fire_cooldowns: Array[int]:
	get: return weapons.fire_cooldowns
	set(value): weapons.fire_cooldowns = value
## Utility slots (CRF-5): module id of each, "" when empty. Separate from the
## weapon slots; their count comes from the ship file through `ShipLoadout`.
var utility_slots: Array[String] = []
## Rounds and intervals of the secondary slots (#1553); see `SecondaryFire`.
var secondary: SecondaryBay = SecondaryBay.new()

## Salvage hold (SLV-1): parts taken from the mine wait here, by id, until slotted.
const HOLD_CAPACITY: int = 1
var hold_capacity: int = HOLD_CAPACITY  # Plus the crew's salvage slots; the sim hashes `CrewBonus` (#1386).
## Part ids in the order they were taken, at most `hold_capacity`.
var hold: Array[String] = []
## Whether the slot control was held on the last tick this ship was stepped.
## Slotting needs a fresh press (#600): with the click held while flying
## through a part, the part would otherwise be swapped in on the very next
## tick and the old weapon dropped, which looked like nothing was taken. Not
## hashed: it is the last tick's input, which a replay already holds, and a
## held control with an empty hold must not change the run.
var slot_was_held: bool = false
## The slot popup's answer on the last tick, so a choice acts once per change
## (`PartSlotting`). Not hashed, for the reason above.
var slot_choice_was: int = ShipInput.SLOT_CHOICE_NONE
## Set by `ExitRule` when the ship leaves through the exit during the meltdown
## (RUN-3); `Sim` then stops stepping it and nothing can hit it. Not in this
## state's hash: `Sim` hashes it with the reactor, so levels without one keep
## their hashes.
var escaped: bool = false
## Where the primary guns point, in ship space, as a unit vector (CMB-6). It
## follows `ShipInput.aim_q` inside the look-aim cone at the gimbal rate
## (`LookAim.turn_gun`); primary shots leave along it. Rests on the nose.
var gun_direction: Vector3 = LookAim.NOSE
## The headlight (CMB-5), on at the start; `HeadlightSwitch` flips it. Hashed only
## while off; the last tick's press is not hashed, like `slot_was_held`.
var headlight_on: bool = true
var headlight_was_held: bool = false

const MIN_WALL_RESTITUTION: float = 0.05
## The components this ship took on the level, by kind (#3017), beside the
## sim's shared `collected`, so the escape screen can say who brought out what.
## Out of `ShipState.state_hash`, which the sim's `collected` already covers.
var taken: Dictionary[String, int] = {}
