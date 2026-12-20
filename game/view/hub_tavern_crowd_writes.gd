class_name HubTavernCrowdWrites
extends RefCounted

## The tavern crowd's instance writes, spread over frames (#2584, PRF-1,
## PRF-2, CRW-2): `HubTavernCrowd.seat` and `split` only decide which miners
## are full figures and which are stand-ins; `plan` lists the miners drawn
## otherwise, and `step` writes at most the hall's `instances_per_frame`
## instances of them a frame.
##
## A drawn miner keeps its slot while it stays on its side, so a split writes
## only the miners that cross. On presets 2 to 4 the pilot walks about the base
## with no cover (CMF-8), so a crossing miner leaves one multimesh and joins
## the other within one step: once drawn, every miner shows exactly once in
## every frame. Until its turn comes it shows as it did before the split.
## Only a seating, which the base's arrival fade covers, shows miners arriving
## over some frames.
##
## Each multimesh's drawn miners fill its leading slots and it shows no more
## than those, so a slot with nothing or something old in it never draws.
##
## A walker (#2789) is moved in his slot by `move`, counted apart: at most one
## write a frame for each, the file's `standing.walk_writes_per_frame` in all.
## Presentation only (ARC-3, MP-2).

enum Side { NONE, NEAR, FAR }

## The most instances one entry of the list writes: two miners changing
## places, or one leaving a gap the last slot's miner fills.
const WRITES_PER_MOVE: int = 2

## The place each shown slot of the full figures and of the stand-ins draws.
var near_drawn: PackedInt32Array = PackedInt32Array()
var far_drawn: PackedInt32Array = PackedInt32Array()
## Each place's side as drawn now, its slot there, and the custom data it was
## last written with.
var sides: PackedByteArray = PackedByteArray()
var slots: PackedInt32Array = PackedInt32Array()
var looks: PackedColorArray = PackedColorArray()
## The side the last `plan` gave each place.
var wanted: PackedByteArray = PackedByteArray()
## Places still to write, in order, each with the place it changes sides with
## (-1 for none); `cursor` is the next.
var todo: PackedInt32Array = PackedInt32Array()
var partners: PackedInt32Array = PackedInt32Array()
var cursor: int = 0
## Instances written by the last `step`, and in all, for the tests.
var written_last: int = 0
var written_total: int = 0
## Walkers moved in their slots, in all.
var moved_total: int = 0


func _init(places: int) -> void:
	sides.resize(places)
	slots.resize(places)
	looks.resize(places)
	wanted.resize(places)


## Lists what differs between the miners drawn and `crowd`'s split: crossings
## first, in pairs where one goes each way, so the full figures never pass the
## hall's `max_near`; then new looks; then the miners not drawn yet, the full
## figures first.
func plan(crowd: HubTavernCrowd) -> void:
	todo.clear()
	partners.clear()
	cursor = 0
	# A smaller crew is hidden at once and drawn again. Its size alone does not
	# tell: a hall still being drawn can show few miners, but from past its end.
	if sides.find(Side.NEAR, crowd.shown()) >= 0 or sides.find(Side.FAR, crowd.shown()) >= 0:
		_clear(crowd)
	for place: int in crowd.near_places:
		wanted[place] = Side.NEAR
	for place: int in crowd.far_places:
		wanted[place] = Side.FAR
	var to_near: PackedInt32Array = PackedInt32Array()
	var to_far: PackedInt32Array = PackedInt32Array()
	var arriving: PackedInt32Array = PackedInt32Array()
	var restyled: PackedInt32Array = PackedInt32Array()
	for place: int in crowd.near_places + crowd.far_places:
		if sides[place] == Side.NONE:
			arriving.append(place)
		elif sides[place] != wanted[place]:
			(to_near if wanted[place] == Side.NEAR else to_far).append(place)
		elif looks[place] != crowd.customs[place]:
			restyled.append(place)
	var pairs: int = mini(to_near.size(), to_far.size())
	for i: int in pairs:
		_list(to_near[i], to_far[i])
	for alone: PackedInt32Array in [to_far.slice(pairs), to_near.slice(pairs), restyled, arriving]:
		for place: int in alone:
			_list(place, -1)


## Draws `place`'s miner where `crowd` has him now and as he strides; one not drawn yet is written so in his turn.
func move(crowd: HubTavernCrowd, place: int) -> void:
	if sides[place] == Side.NONE:
		return
	var many: MultiMesh = crowd.multimesh if sides[place] == Side.NEAR else crowd.far.multimesh
	many.set_instance_transform(slots[place], crowd.transforms[place])
	if looks[place] != crowd.customs[place]:
		many.set_instance_custom_data(slots[place], crowd.customs[place])
		looks[place] = crowd.customs[place]
	moved_total += 1


## Whether miners are still to be written.
func pending() -> bool:
	return cursor < todo.size()


## One frame's writes into `crowd`'s multimeshes, at most `budget`; returns how
## many were written. Sets how many instances each multimesh shows.
func step(crowd: HubTavernCrowd, budget: int) -> int:
	written_last = 0
	while pending() and written_last + WRITES_PER_MOVE <= budget:
		var place: int = todo[cursor]
		var partner: int = partners[cursor]
		cursor += 1
		if partner >= 0:
			_swap(crowd, place, partner)
		elif sides[place] != wanted[place]:
			if sides[place] != Side.NONE:
				_leave(crowd, place)
			_join(crowd, place)
		elif looks[place] != crowd.customs[place]:
			_write(crowd, place, sides[place], slots[place])
	_show(crowd)
	return written_last


func _list(place: int, partner: int) -> void:
	todo.append(place)
	partners.append(partner)


## Two drawn miners on opposite sides take each other's slot.
func _swap(crowd: HubTavernCrowd, a: int, b: int) -> void:
	var a_side: int = sides[a]
	var a_slot: int = slots[a]
	_write(crowd, a, sides[b], slots[b])
	_write(crowd, b, a_side, a_slot)


## Takes `place` off its side; the last slot's miner fills the gap.
func _leave(crowd: HubTavernCrowd, place: int) -> void:
	var side: int = sides[place]
	var last: int = _count(side) - 1
	var moved: int = near_drawn[last] if side == Side.NEAR else far_drawn[last]
	if moved != place:
		_write(crowd, moved, side, slots[place])
	_resize(side, last)
	sides[place] = Side.NONE


func _join(crowd: HubTavernCrowd, place: int) -> void:
	var side: int = wanted[place]
	var slot: int = _count(side)
	_resize(side, slot + 1)
	_write(crowd, place, side, slot)


func _write(crowd: HubTavernCrowd, place: int, side: int, slot: int) -> void:
	var many: MultiMesh = crowd.multimesh if side == Side.NEAR else crowd.far.multimesh
	many.set_instance_transform(slot, crowd.transforms[place])
	many.set_instance_custom_data(slot, crowd.customs[place])
	if side == Side.NEAR:
		near_drawn[slot] = place
	else:
		far_drawn[slot] = place
	sides[place] = side
	slots[place] = slot
	looks[place] = crowd.customs[place]
	written_last += 1
	written_total += 1


func _clear(crowd: HubTavernCrowd) -> void:
	near_drawn.clear()
	far_drawn.clear()
	sides.fill(Side.NONE)
	_show(crowd)


func _show(crowd: HubTavernCrowd) -> void:
	crowd.multimesh.visible_instance_count = near_drawn.size()
	crowd.far.multimesh.visible_instance_count = far_drawn.size()


func _count(side: int) -> int:
	return near_drawn.size() if side == Side.NEAR else far_drawn.size()


func _resize(side: int, count: int) -> void:
	if side == Side.NEAR:
		near_drawn.resize(count)
	else:
		far_drawn.resize(count)
