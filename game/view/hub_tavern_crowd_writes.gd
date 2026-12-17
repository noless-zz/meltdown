class_name HubTavernCrowdWrites
extends RefCounted

## The tavern crowd's instance writes, spread over frames (#2584, PRF-1,
## PRF-2, CRW-2): `HubTavernCrowd.seat` and `split` only decide which place
## each full figure's and stand-in's slot shows, and `step` writes at most the
## hall's `instances_per_frame` of them a frame, the full figures first. A slot
## that already shows its place, with that place's look unchanged, is not
## written again, so walking back to the seat or reopening the base with the
## same crew writes only what moved.
##
## While slots are still being written, a multimesh shows no more instances
## than the leading slots written so far, so an unwritten slot never draws a
## figure at the room's origin. Until the writes catch up a miner may show
## twice or not at all for a few frames; the base opens and hops under a
## cover, so the pilot does not see it. Presentation only (ARC-3, MP-2).

## The place each full figure's and stand-in's slot shows now, -1 when the slot
## was never written.
var near_drawn: PackedInt32Array = PackedInt32Array()
var far_drawn: PackedInt32Array = PackedInt32Array()
## 1 for a place whose custom data changed since it was last written.
var restyled: PackedByteArray = PackedByteArray()
## How many leading slots of each multimesh hold a place.
var near_filled: int = 0
var far_filled: int = 0
## The next slot `step` looks at: the full figures' slots, then the stand-ins'.
var cursor: int = 0
## Instances written by the last `step`, and in all, for the tests.
var written_last: int = 0
var written_total: int = 0


func _init(places: int) -> void:
	near_drawn.resize(places)
	near_drawn.fill(-1)
	far_drawn.resize(places)
	far_drawn.fill(-1)
	restyled.resize(places)
	restyled.fill(0)


## The next steps write the crowd's slots again from the first.
func restart() -> void:
	cursor = 0


## Whether slots are still to be looked at.
func pending(crowd: HubTavernCrowd) -> bool:
	return cursor < crowd.near_count + crowd.far_count


## One frame's writes into `crowd`'s multimeshes, at most `budget`; returns how
## many were written. Sets how many instances each multimesh shows.
func step(crowd: HubTavernCrowd, budget: int) -> int:
	var written: int = 0
	var total: int = crowd.near_count + crowd.far_count
	while cursor < total and written < budget:
		if cursor < crowd.near_count:
			var place: int = crowd.near_places[cursor]
			if near_drawn[cursor] != place or restyled[place] == 1:
				_write(crowd.multimesh, cursor, crowd, place)
				near_drawn[cursor] = place
				written += 1
			near_filled = maxi(near_filled, cursor + 1)
		else:
			var slot: int = cursor - crowd.near_count
			var place: int = crowd.far_places[slot]
			if far_drawn[slot] != place or restyled[place] == 1:
				_write(crowd.far.multimesh, slot, crowd, place)
				far_drawn[slot] = place
				written += 1
			far_filled = maxi(far_filled, slot + 1)
		cursor += 1
	crowd.multimesh.visible_instance_count = mini(crowd.near_count, near_filled)
	crowd.far.multimesh.visible_instance_count = mini(crowd.far_count, far_filled)
	written_last = written
	written_total += written
	return written


func _write(many: MultiMesh, slot: int, crowd: HubTavernCrowd, place: int) -> void:
	many.set_instance_transform(slot, crowd.transforms[place])
	many.set_instance_custom_data(slot, crowd.customs[place])
	restyled[place] = 0
