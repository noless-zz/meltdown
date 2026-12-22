extends RefCounted

## What the tavern crowd's tests ask of the instances it draws: each miner once,
## where the last split has him, and no more written in a frame than allowed
## (#2584, PRF-1, CRW-2). A base script, so the tests keep under the 300-line
## limit and the walkers' tests use the same copy (#2835).

## Far more frames than any walk or crowd here takes.
const MAX_FRAMES: int = 2000


## Flies `crowd`'s frames until it is settled; the instances written in each.
## Fails the caller through an empty list when it never settles.
static func _frames(crowd: HubTavernCrowd) -> Array[int]:
	var written: Array[int] = []
	for frame: int in MAX_FRAMES:
		if crowd.settled():
			return written
		written.append(crowd.work())
	return []


## "" when the instances the multimeshes show now draw each of `count` miners
## exactly once, whichever way.
static func _each_once(crowd: HubTavernCrowd, count: int) -> String:
	var near_shown: int = crowd.multimesh.visible_instance_count
	var far_shown: int = crowd.far.multimesh.visible_instance_count
	if near_shown > crowd.writes.near_drawn.size() or far_shown > crowd.writes.far_drawn.size():
		return "%d and %d instances shown, more than the slots that hold a miner" % [near_shown, far_shown]
	var times: PackedInt32Array = PackedInt32Array()
	times.resize(crowd.places.size())
	for place: int in crowd.writes.near_drawn.slice(0, near_shown) + crowd.writes.far_drawn.slice(0, far_shown):
		times[place] += 1
	var missing: int = 0
	var doubled: int = 0
	for place: int in times.size():
		missing += 1 if place < count and times[place] == 0 else 0
		doubled += 1 if times[place] > 1 or (place >= count and times[place] > 0) else 0
	if missing + doubled > 0:
		return "%d miners missing and %d doubled or not of the crew" % [missing, doubled]
	return ""


## "" when every shown miner is drawn exactly once, as the last split and its
## role have it.
static func _in_place(crowd: HubTavernCrowd) -> String:
	if crowd.multimesh.visible_instance_count != crowd.near_count \
			or crowd.far.multimesh.visible_instance_count != crowd.far_count:
		return "%d and %d instances shown for %d full figures and %d stand-ins" % [
			crowd.multimesh.visible_instance_count, crowd.far.multimesh.visible_instance_count, crowd.near_count, crowd.far_count]
	if _sorted(crowd.writes.near_drawn) != crowd.near_places or _sorted(crowd.writes.far_drawn) != crowd.far_places:
		return "the miners drawn near and far are not the split's"
	for place: int in crowd.shown():
		if crowd.writes.looks[place] != crowd.customs[place]:
			return "place %d still waits for its look" % place
	return _each_once(crowd, crowd.shown())


static func _sorted(drawn: PackedInt32Array) -> PackedInt32Array:
	var ordered: PackedInt32Array = drawn.duplicate()
	ordered.sort()
	return ordered


## The largest of `written`, and a message when it is over `budget`.
static func _over(written: Array[int], budget: int, what: String) -> String:
	for frame: int in written.size():
		if written[frame] > budget:
			return "%s: frame %d wrote %d instances, over the file's %d" % [what, frame + 1, written[frame], budget]
	return ""
