class_name ReplayTickLine
extends RefCounted

## Writes and reads a replay's tick lines: one line per tick, the integers of
## each ship's `ShipInput`. Split out of `ReplayLines`, which had reached its
## size limit; the format is documented on `Replay`, and the version numbers
## are `ReplayLines`' constants.
##
## A column is only ever added at a new format version, and a replay that does
## not use it is still written as the older version, so every file recorded
## before reads back, and is written back, exactly as it was (ARC-2).


## One tick: ten integers per ship, eleven when `version` has the secondary
## fire column, twelve when it has the headlight column, and three more for a
## ship aiming off the nose; ships joined by `Replay.SHIP_SEPARATOR`. `version`
## is the version the replay is written as: a column newer than it is left out,
## which is only right when `frames_version` says no tick needs it.
static func text(frame: Array, version: int = 0) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for input: ShipInput in frame:
		var t: Vector3i = input.thrust_q
		var r: Vector3i = input.turn_q
		var part: String = "%d %d %d %d %d %d %d %d %d %d" % [
			t.x, t.y, t.z, r.x, r.y, r.z, 1 if input.afterburner else 0,
			1 if input.reset_to_start else 0, 1 if input.fire_primary else 0,
			slot_column(input)]
		if version >= ReplayLines.SECONDARY_VERSION:
			part += " %d" % (1 if input.fire_secondary else 0)
		if version >= ReplayLines.HEADLIGHT_VERSION:
			part += " %d" % (1 if input.headlight_toggle else 0)
		# Only an aim off the nose is written, so ticks that never aimed read
		# exactly as before (CMB-6).
		if input.aims_off_nose():
			var a: Vector3i = input.aim_q
			part += " %d %d %d" % [a.x, a.y, a.z]
		parts.append(part)
	return Replay.SHIP_SEPARATOR.join(parts)


## Appends the tick to `replay.frames`, with one input per ship. Returns "" or
## a problem without the line number, which `Replay.from_text` adds.
static func parse(replay: Replay, line: String, version: int) -> String:
	var groups: PackedStringArray = line.split("|")
	if groups.size() != replay.ship_count:
		return "expected inputs for %d ships, found %d" % [replay.ship_count, groups.size()]
	var expected: int = numbers_per_ship(version)
	var inputs: Array[ShipInput] = []
	for group: String in groups:
		var words: PackedStringArray = group.split(" ", false)
		var aimed: bool = version >= ReplayLines.AIM_VERSION and words.size() == expected + 3
		if words.size() != expected and not aimed:
			if version >= ReplayLines.AIM_VERSION:
				return "each ship needs %d numbers, or %d with an aim, found %d" % [expected,
					expected + 3, words.size()]
			return "each ship needs %d numbers, found %d" % [expected, words.size()]
		var values: Array[int] = []
		for word: String in words:
			if not word.is_valid_int():
				return "'%s' is not a whole number" % word
			values.append(word.to_int())
		# Only 0 and 1 are accepted, so a typo cannot be read as "on".
		var afterburner: int = values[6] if expected >= 7 else 0
		if afterburner != 0 and afterburner != 1:
			return "afterburner must be 0 or 1, found %d" % afterburner
		var reset: int = values[7] if expected >= 8 else 0
		if reset != 0 and reset != 1:
			return "reset must be 0 or 1, found %d" % reset
		var fire: int = values[8] if expected >= 9 else 0
		if fire != 0 and fire != 1:
			return "fire must be 0 or 1, found %d" % fire
		var slot: int = values[9] if expected >= 10 else 0
		var slot_max: int = 1 + 2 * ShipInput.SLOT_CHOICE_DUMP if version >= ReplayLines.CHOICE_VERSION else 1
		if slot < 0 or slot > slot_max:
			return "slot must be 0 to %d, found %d" % [slot_max, slot]
		var secondary: int = values[10] if expected >= 11 else 0
		if secondary != 0 and secondary != 1:
			return "fire secondary must be 0 or 1, found %d" % secondary
		var headlight: int = values[11] if expected >= 12 else 0
		if headlight != 0 and headlight != 1:
			return "headlight must be 0 or 1, found %d" % headlight
		var input: ShipInput = ShipInput.new(
			Vector3i(values[0], values[1], values[2]),
			Vector3i(values[3], values[4], values[5]),
			afterburner == 1, reset == 1, fire == 1, slot % 2 == 1)
		input.slot_choice = slot / 2
		input.fire_secondary = secondary == 1
		input.headlight_toggle = headlight == 1
		if aimed:
			var aim: Vector3i = Vector3i(values[expected], values[expected + 1], values[expected + 2])
			if not ShipInput.aim_q_valid(aim) or aim == ShipInput.NOSE_AIM_Q:
				return "aim %s must be off the nose, not zero, each axis within -%d..%d" % [aim,
					ShipInput.SCALE, ShipInput.SCALE]
			input.aim_q = aim
		inputs.append(input)
	replay.frames.append(inputs)
	return ""


## The slot column of `input`: the click, plus twice the popup's choice.
static func slot_column(input: ShipInput) -> int:
	return (1 if input.slot_held else 0) + 2 * input.slot_choice


## The version a replay with `frames` needs at least: HEADLIGHT_VERSION when
## any input presses the headlight switch, else SECONDARY_VERSION when any
## fires the secondaries, else CHOICE_VERSION when any carries a slot choice,
## else 0, so every replay without them is written exactly as before.
static func frames_version(frames: Array) -> int:
	var version: int = 0
	for frame: Array in frames:
		for input: ShipInput in frame:
			if input.headlight_toggle:
				return ReplayLines.HEADLIGHT_VERSION
			if input.fire_secondary:
				version = maxi(version, ReplayLines.SECONDARY_VERSION)
			elif input.slot_choice != ShipInput.SLOT_CHOICE_NONE:
				version = maxi(version, ReplayLines.CHOICE_VERSION)
	return version


## How many numbers each ship has on a tick line of `version`, before any aim.
static func numbers_per_ship(version: int) -> int:
	if version == 1:
		return 6
	if version <= 3:
		return 7
	if version <= 5:
		return 8
	if version <= 10:
		return 9
	if version < ReplayLines.SECONDARY_VERSION:
		return 10
	if version < ReplayLines.HEADLIGHT_VERSION:
		return 11
	return 12
