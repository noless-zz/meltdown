extends RefCounted

## One run of three levels flown by a host and two joiners on slow links (#3022):
## a joiner picks the first shaft, the host the second. With `with_cut` the other
## joiner is cut off for good while level 2 is loading, and the two left fly on.

const Team := preload("res://tests/net_soak_run_team.gd")
const PLAYERS: int = 3
const RUN_SEED: int = 3022
const PICKER: int = 2
const CUT: int = 1
## Agreed ticks everyone flies on each level.
const LEVEL_TICKS: int = 600

var with_cut: bool = false
var level_ticks: int = LEVEL_TICKS
var team: Team = null


## `short` flies half the ticks and does not sit out the game's waits, for CI.
func _init(link_seed: int, p_with_cut: bool, short: bool = false) -> void:
	with_cut = p_with_cut
	team = Team.new(link_seed, short)
	if short:
		level_ticks = LEVEL_TICKS / 2


## Flies it; "" or the first problem, with the level it came on.
func fly() -> String:
	var problem: String = _fly()
	team.stop()
	return problem


func summary() -> String:
	var took: PackedStringArray = []
	for ticks: int in team.changes:
		took.append("%.1f s" % seconds(ticks))
	return "link seed %d%s: level changes in %s; %d packets lost in %.0f s" % [team.link_seed,
		", a joiner cut off" if with_cut else "", ", ".join(took), team.lost(), seconds(team.ticks)]


static func seconds(ticks: int) -> float:
	return float(ticks) / NetMeter.TICKS_PER_SECOND


func _fly() -> String:
	var problem: String = team.start(PLAYERS, RUN_SEED)
	if problem == "":
		problem = team.fly_level(0, level_ticks)
	if problem != "":
		return "level 1: %s" % problem
	for level: int in [1, 2]:
		var cut: int = CUT if with_cut and level == 1 else -1
		problem = team.change_level(PICKER if level == 1 else 0, cut)
		if problem == "":
			problem = team.fly_level(level, level_ticks)
		if problem != "":
			return "level %d: %s" % [level + 1, problem]
	return "" if team.lost() > 0 else "no packet was lost, so the loss was not exercised"
