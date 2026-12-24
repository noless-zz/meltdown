extends RefCounted

## A replay's friendly fire line (#2932, ARC-2, MP-2): it round-trips in its own
## format version, a replay without it has the rule off and is written as
## before, a bad line is refused, the co-op header hands it to every peer, and
## a flight with the rule on gives the same hashes every time.

const LINE: String = "friendly_fire {\"damage_factor\":0.75}"
const CANNON: String = "res://data/weapons/pulse_cannon.json"
const TICKS: int = 240


func _text(version: int, extra: String) -> String:
	return "meltdown-replay %d\nseed 1\nships 1\n%sinputs\n0 0 0 0 0 0 0 0 0 0 0 0\n" % [version, extra]


## Two ships nose to tail, ship 0 firing at ship 1's back all the way.
func _duel(rule: FriendlyFire) -> Replay:
	var replay: Replay = Replay.new(7, 2)
	replay.set_start_pose(0, Vector3.ZERO, Vector3.FORWARD)
	replay.set_start_pose(1, Vector3(0.0, 0.0, -20.0), Vector3.FORWARD)
	replay.loadout = ShipLoadout.new()
	replay.loadout.set_slot("primary", 0, "pulse_cannon",
		WeaponDef.parse_json(FileAccess.get_file_as_string(CANNON)))
	replay.friendly_fire = rule
	for tick: int in TICKS:
		var shooter: ShipInput = ShipInput.new()
		shooter.fire_primary = true
		var inputs: Array[ShipInput] = [shooter, ShipInput.new()]
		replay.add_tick(inputs)
	return replay


func test_the_line_round_trips() -> String:
	var replay: Replay = Replay.from_text(_text(32, LINE + "\n"))
	if replay.error != "":
		return replay.error
	if replay.friendly_fire == null or replay.friendly_fire.damage_factor != 0.75:
		return "the line was not read"
	var text: String = replay.to_text()
	if not text.begins_with("meltdown-replay 32\n") or not text.contains("\n" + LINE + "\n"):
		return "written back as:\n%s" % text
	var sim: Sim = replay.run()
	if sim == null or sim.rules.friendly_fire == null or sim.rules.friendly_fire.damage_factor != 0.75:
		return "the run flew without the replay's rule"
	return ""


func test_without_the_line_it_is_off_and_written_as_before() -> String:
	var replay: Replay = Replay.from_text(_text(32, ""))
	if replay.error != "" or replay.friendly_fire != null or replay.run().rules.friendly_fire != null:
		return "a replay without the line has the rule on, or '%s'" % replay.error
	if replay.to_text().begins_with("meltdown-replay 32") or replay.to_text().contains("friendly_fire"):
		return "a replay without the rule was written with it"
	return ""


func test_bad_lines_are_refused() -> String:
	var cases: Dictionary = {
		_text(31, LINE + "\n"): "line 4: a friendly_fire line needs format version 32 or later",
		_text(32, LINE + "\n" + LINE + "\n"): "line 5: 'friendly_fire' appears twice",
		_text(32, "friendly_fire {}\n"): "line 4: friendly_fire: missing key \"damage_factor\"",
		LINE + "\n" + _text(32, ""): "line 1: the first line must be 'meltdown-replay <version>'",
	}
	for text: String in cases:
		var replay: Replay = Replay.from_text(text)
		if replay.error != cases[text]:
			return "%s: got '%s'" % [text.c_escape(), replay.error]
	return ""


func test_the_coop_header_carries_the_rule_to_every_peer() -> String:
	var level: Replay = Replay.new(3, 1)
	level.friendly_fire = FriendlyFire.new()
	var host: Replay = CoopStart.header(level, 2)
	if host == null or host.friendly_fire == null:
		return "the co-op header lost the rule"
	var client: Replay = Replay.from_text(host.to_text())
	if client.error != "" or client.run().rules.friendly_fire == null:
		return "a client's sim has the rule off: '%s'" % client.error
	return ""


func test_a_flight_with_the_rule_on_repeats_its_hash() -> String:
	var on: Replay = _duel(FriendlyFire.new())
	var first: Sim = on.run()
	if first == null:
		return on.run_error
	if first.ships[1].shield >= first.ships[1].max_shield and first.ships[1].hull >= first.ships[1].max_hull:
		return "ship 1 was never hit, so this proves nothing"
	if first.ships[0].hull != first.ships[0].max_hull or first.ships[0].shield != first.ships[0].max_shield:
		return "the shooter was hurt"
	var again: Replay = Replay.from_text(on.to_text())
	if again.error != "":
		return again.error
	if on.run().state_hash() != first.state_hash() or again.run().state_hash() != first.state_hash():
		return "the same seed and inputs gave another hash"
	if _duel(null).run().state_hash() == first.state_hash():
		return "the rule changed nothing"
	return ""
