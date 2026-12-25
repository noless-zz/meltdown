class_name StorySeed
extends RefCounted

## The seed a profile keeps for its miners' stories (CRW-5, #3003): how one is
## drawn and what counts as one in a save. Deliberately unseeded: it is drawn
## once per profile and only the stories read it, nothing in play (ARC-1).

const MIN: int = 1
const MAX: int = 2147483647
## A profile that has no seed yet.
const NONE: int = 0

## One for every draw: `randomize` reads the clock, so a new generator per draw
## gave the same seed twice within a microsecond.
static var _generator: RandomNumberGenerator = _randomized()


static func draw() -> int:
	return _generator.randi_range(MIN, MAX)


static func _randomized() -> RandomNumberGenerator:
	var generator: RandomNumberGenerator = RandomNumberGenerator.new()
	generator.randomize()
	return generator


## `value`, as JSON gives it, as a seed; `NONE` when it is not one. A bad seed is
## no reason to refuse a save: a new one costs the pilot nothing but some words.
static func read(value: Variant) -> int:
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return NONE
	var number: float = float(value)
	if not is_finite(number) or number != floorf(number) or number < float(MIN) or number > float(MAX):
		return NONE
	return int(number)
