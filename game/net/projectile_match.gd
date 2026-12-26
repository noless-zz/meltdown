class_name ProjectileMatch
extends RefCounted

## Finds the bolt a co-op prediction replay replaced (#2396, from the first
## co-op headset run). A client's predicted sim is made a fresh copy of the
## agreed sim, flown ahead, again and again as the host moves on (`ClientPrediction`),
## so every projectile in it is a new object each time. The view and the sound
## tell a new shot from one already drawn by the object, so without this every
## bolt looked newly fired and newly ended on every tick: a muzzle flash, an
## impact flash, sparks and a shot and impact sound per bolt per tick, filling
## the view. Matching each new object to the bolt it continues keeps one copy
## for the whole flight, as in solo play.
##
## Plain values only: it reads the copies and the projectiles it is given and
## writes nothing (MP-2).

## Ticks a bolt may have flown since the copy was taken: a replay can step
## more than one tick between two snapshots.
const MAX_TICKS_BETWEEN: int = 3
## How far a replayed bolt may stand from where its copy said it would be, in
## metres. A correction moves a bolt a little; another shot from the same slot
## a tick apart is a whole tick's flight away.
const MAX_SHIFT_M: float = 0.5


## The copy in `orphans` that `projectile` continues, removed from `orphans`,
## or null for a new shot: same owner and slot, a little older, and nearest
## where its own flight would have taken it.
static func take(projectile: Projectile, orphans: Array[Projectile]) -> Projectile:
	var best: int = -1
	var best_m: float = MAX_SHIFT_M
	for index: int in orphans.size():
		var copy: Projectile = orphans[index]
		var ticks: int = copy.ticks_left - projectile.ticks_left
		if copy.owner_index != projectile.owner_index or copy.slot != projectile.slot \
				or copy.secondary_slot != projectile.secondary_slot or ticks < 0 or ticks > MAX_TICKS_BETWEEN:
			continue
		var expected: Vector3 = copy.position + copy.velocity * ShipState.TICK_DT * ticks
		var shift: float = expected.distance_to(projectile.position)
		if shift <= best_m:
			best = index
			best_m = shift
	if best < 0:
		return null
	var found: Projectile = orphans[best]
	orphans.remove_at(best)
	return found
