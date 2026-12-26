extends SceneTree

## What flying the own ship ahead costs, measured headless (#2934, PRF-9). Run
## by hand, not in CI, since runners differ:
##
##   godot --headless --path game -s res://tests/prediction_cost.gd
##   godot --headless --path game -s res://tests/prediction_cost.gd -- --level-seed=7 --rounds=5
##   godot --headless --path game -s res://tests/prediction_cost.gd -- --level-seed=23 --ahead=20
##
## It builds the co-op level of a seed as a launch does, with drops, miners and
## the alarm on, and steps an agreed sim with nobody steering. A
## `ClientPrediction` follows it `--ahead` ticks in front (2 when not given). For 2 and
## 4 players it prints microseconds per 60 Hz tick, each the median over all rounds:
##
## - copy: one `SimSnapshot.copy` of the agreed sim, on its own
## - step: one tick of the agreed sim
## - agreed: `ClientPrediction.on_agreed`, a copy and the replay on top of it
## - own: that and the own ship's next tick (`apply_own`), with the longest one: per
##   tick its quickest round counts, so that a hiccup of the machine does not (#3104)
##
## Only public calls are used, so the script also runs on older code: copy it
## there to compare. The final hash must be the same before and after a change.

const TICKS: int = 600


## What the rounds of one line took, in microseconds.
class Timed:
	extends RefCounted
	var copies: Array[int] = []
	var steps: Array[int] = []
	var agreeds: Array[int] = []
	var owns: Array[int] = []
	var quickest: Array[int] = []
	var robots: int = 0
	var final_hash: int = 0


var _ahead: int = 2


func _init() -> void:
	_ahead = clampi(int(_arg("--ahead=", "2")), 1, ClientPrediction.MAX_AHEAD)
	var level_seed: int = int(_arg("--level-seed=", "12345"))
	var rounds: int = maxi(int(_arg("--rounds=", "3")), 1)
	print("Prediction cost: level seed %d, %d ticks, %d rounds, %d ticks ahead, us per tick" % [
			level_seed, TICKS, rounds, _ahead])
	var problem: Array[String] = []
	for players: int in [2, 4]:
		var header: Replay = ServerMain.header_for(level_seed, players, problem, RunLevelRules.load_files())
		if header == null:
			printerr("Prediction cost: %s" % problem[0])
			quit(1)
			return
		_measure(header, players, rounds)
	quit(0)


## One line with the reactor alive and one with it dead, when the sim also
## looks for its exit and the debris falls.
func _measure(header: Replay, players: int, rounds: int) -> void:
	for meltdown: bool in [false, true]:
		var timed: Timed = Timed.new()
		for round_index: int in rounds:
			_fly(header, meltdown, timed)
		print("  %d players, %d robots, %s: copy %d, step %d, agreed %d, own %d, longest %d; hash %d" % [players,
				timed.robots, "meltdown" if meltdown else "reactor alive", _median(timed.copies),
				_median(timed.steps), _median(timed.agreeds), _median(timed.owns),
				timed.quickest.max(), timed.final_hash])


func _fly(header: Replay, meltdown: bool, timed: Timed) -> void:
	var agreed: Sim = header.run()
	timed.robots = agreed.robots.size()
	if meltdown:
		agreed.reactor.apply_damage(agreed.reactor.hull)
		agreed.reactor.meltdown_ticks_left = TICKS * 2
	var spare: Sim = Sim.new()
	var prediction: ClientPrediction = ClientPrediction.new(agreed)
	prediction.own_ship = 0
	for i: int in _ahead:
		prediction.apply_own(ShipInput.new())
	for i: int in TICKS:
		var inputs: Array[ShipInput] = []
		for ship: int in agreed.ships.size():
			inputs.append(ShipInput.new())
		var sampled: int = Time.get_ticks_usec()
		prediction.apply_own(ShipInput.new())
		var from: int = Time.get_ticks_usec()
		agreed.step(inputs)
		var stepped: int = Time.get_ticks_usec()
		prediction.on_agreed(agreed, inputs)
		var followed: int = Time.get_ticks_usec()
		SimSnapshot.copy(agreed, spare)
		timed.copies.append(Time.get_ticks_usec() - followed)
		timed.agreeds.append(followed - stepped)
		timed.steps.append(stepped - from)
		var own: int = from - sampled + followed - stepped
		timed.owns.append(own)
		if i == timed.quickest.size():
			timed.quickest.append(own)
		timed.quickest[i] = mini(timed.quickest[i], own)
	timed.final_hash = agreed.state_hash()
	if spare.state_hash() != timed.final_hash:
		printerr("Prediction cost: the copy's hash differs from the sim's")


func _median(values: Array[int]) -> int:
	values.sort()
	return values[values.size() / 2]


func _arg(prefix: String, fallback: String) -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return fallback
