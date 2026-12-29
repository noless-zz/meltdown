class_name CoopRun
extends RunWiring

## The run a co-op team flies together (#2391, RUN-1, MP-1, MP-2). Every peer
## builds it from the launch's run seed with a profile kept in memory, so the
## plan has the same levels on every headset, and as many as the launch names:
## the host's next solo run's (#2996, `levels_after`). After each escape every peer
## computes the same shaft offer, and the team votes (decision record 0024, #3151):
## a confirm on any panel is held in `requested` as that pilot's vote; a client's
## goes to the host (`CoopNextLevel.follow`), which counts (`count_votes`). Every
## client takes the choice from the next-level message (`take_host_choice`). The
## choice closes every panel, the host's too (`chosen_elsewhere`).
##
## What a pilot keeps from an escape is banked into their own profile by
## `CoopFlight.bank`; this run's own profile is thrown away with it. It sits
## beside `main.gd` with `RunWiring`.

var is_host: bool = false
## How many levels the run has, as launched; 0 for a first run's (#2996).
var levels: int = 0
## The shaft chosen into the current level since the last escape; "" before.
var chose: String = ""
## The host-only choice over `state`; null when the run file was rejected.
var shaft: CoopShaftChoice = null
## The shaft this player voted for, waiting for the team; "" for none.
var requested: String = ""
## Client: the vote last sent to the host, so it goes once.
var requested_sent: String = ""
## The ship that first voted for the shaft chosen; -1 before. A client reads it
## from the next-level message (#2921).
var chosen_by: int = -1
## The team's votes: counted here on the host, as the host told them on a client.
var vote: CoopShaftVote = CoopShaftVote.new()
## Host: the ships whose pilots are in the game, from `count_votes`; its own alone
## until a game says who else is.
var pilots: Array[int] = [0]
## Host: the votes last told to the clients, so that each change goes once.
var votes_told: PackedByteArray = PackedByteArray()
## The ship this pilot flies: 0 on the host, -1 on a client until its game says.
var own_ship: int = -1
## Whether this pilot's statistics count the run as started, and the last level
## whose end they count, -1 before (`CoopRunStats`, #2997).
var start_counted: bool = false
var ended_level: int = -1
## Host: where the save this run was rebuilt from still waits, null for a run
## launched afresh, and the last level it was tried to be let go on (`CoopRunKeep`).
var kept: CoopRunSaveStore = null
var kept_tried: int = -1
## The level the team was launched on: 0, or later for a kept run flown on (`CoopRunRelaunch`, #3207).
var launched_at: int = 0
## Host: when the run was suspended, by its game's clock, and the ships whose pilots were
## told (`CoopRunSuspend`, #3209); -1 and none before.
var suspended_msec: int = -1
var suspend_told: Array[int] = []


func _init(run_seed: int, p_is_host: bool, p_levels: int = 0) -> void:
	levels = p_levels  # Before `super`, which starts the run.
	super(run_seed)
	is_host = p_is_host
	own_ship = 0 if is_host else -1
	if state != null:
		shaft = CoopShaftChoice.new(state, is_host)


## Plans the run with the launch's `levels`: this run's own profile is empty,
## so it cannot say how many runs the host has finished.
func start(run_seed: int, first: String = "", counted: bool = true) -> bool:
	return RunStart.start(self, run_seed, first, counted, levels)


## The levels of a host's co-op run after `finished_runs` finished runs of
## their own, as their next solo run would have (RUN-1); 0 when the run file is rejected.
static func levels_after(finished_runs: int) -> int:
	return RunPlan.build(0, _read(RUN_FILE), finished_runs).level_count()


## Why a joiner cannot fly a launched run of `p_levels` levels, or "": the run
## file never gives that many, so the host's build plans other runs. 0 is a
## launch of one level outside a run.
static func refusal(p_levels: int) -> String:
	var plan: RunPlan = RunPlan.build(0, _read(RUN_FILE))
	if p_levels == 0 or (plan.error == "" and p_levels >= plan.first_levels and p_levels <= plan.cap):
		return ""
	if plan.error != "":
		return "this headset cannot plan the host's run: %s" % plan.error
	return "the host's run has %d levels, this game allows %d to %d" % [p_levels, plan.first_levels, plan.cap]


## Whether a launch for `level_seed` flies the level this run was launched on: a
## joiner follows the host's run only then, so a launch from a tool or test that
## names its own level stays one level, as before #2391.
func starts_at(level_seed: int) -> bool:
	return active() and state.level_index == launched_at and state.current_level_seed() == level_seed


func escape_for_choice(collected: Dictionary, rescued: int = 0) -> Array[String]:
	_clear_choice()
	return super(collected, rescued)


## This pilot votes for `kind`. The vote is held and the panel stays open until
## the team's choice is made (MP-2), so this returns false; only a host with
## nobody else in the game takes the shaft at once, as a solo run would.
func choose(kind: String) -> bool:
	if shaft == null or not awaits_choice() or not state.offer().has(kind):
		return false
	requested = kind
	if not is_host:
		return false
	vote.cast(0, kind)
	return pilots == [0] and _settle(0)


## True once this client's escape has moved the run on and the choice it
## waits for can be taken.
func awaits_choice() -> bool:
	return active() and escape_taken and chose == "" and not suspended and state.needs_choice()


## Client: takes the shaft `kind`, which `picker` first voted for, into level
## `level_index` as the host did, by lot when `tied`. Returns "" or why not,
## changing nothing then (`CoopShaftChoice.apply`).
func take_host_choice(level_index: int, kind: String, picker: int, tied: bool = false) -> String:
	if shaft == null:
		return "the co-op run has no shaft choice"
	var problem: String = shaft.apply(CoopLobbyMessages.encode_shaft(level_index, kind))
	if problem == "":
		chose = kind
		chosen_by = picker
		vote.tied = tied
		print("%s %d: the team's shaft, ship %d's %s, taken into level %d (seed %d)" % [LOG_PREFIX, state.plan.run_seed,
			picker, kind, state.current_depth(), state.current_level_seed()])
	return problem


## Not while the choice into the last level is still due: a pilot who left at the
## shaft choice and came back (#3110) sees the level before it end again, and that
## escape leads to the shafts, not to a won run.
func on_last_level() -> bool:
	return super() and not state.needs_choice()


## Host: takes a joiner's vote for `kind`, sent from `ship` for the shaft into
## level `level_index`, if this choice is open, not yet made and offers it.
func take_vote(ship: int, level_index: int, kind: String) -> bool:
	if not is_host or shaft == null or not awaits_choice() or level_index != state.level_index \
			or not state.offer().has(kind):
		return false
	vote.cast(ship, kind)
	return true


## Host: counts the votes with the ships in `present` in the game at `now_msec`,
## and takes the shaft once the vote is over. True on the call that takes it.
func count_votes(present: Array[int], now_msec: int) -> bool:
	pilots = present
	return is_host and shaft != null and awaits_choice() and _settle(now_msec)


func _settle(now_msec: int) -> bool:
	var level_index: int = state.level_index
	var kind: String = vote.count(pilots, now_msec, state.offer(), state.plan.run_seed, level_index)
	if kind == "" or shaft.pick(kind).is_empty():
		return false
	chose = kind
	chosen_by = vote.first_for(kind)
	print("%s %d: the team's shaft %s, %d of %d votes%s, into level %d (seed %d)" % [LOG_PREFIX, state.plan.run_seed,
		kind, vote.votes_for(kind), vote.votes.size(), " by lot" if vote.tied else "", state.current_depth(),
		state.current_level_seed()])
	return true


## The team's choice is made, by a vote on another headset or by the time
## running out, so this panel closes as on a confirm.
func chosen_elsewhere() -> bool:
	return chose != ""


## True while `kind` is this player's vote waiting for the team.
func holds(kind: String) -> bool:
	return chose == "" and kind != "" and requested == kind


## Host: the run is saved for another day at `now_msec`: its choice closes, and with it
## the open vote (`CoopRunSuspend`, #3209).
func put_by(now_msec: int) -> void:
	suspended = true
	suspended_msec = now_msec
	_clear_choice()


func _clear_choice() -> void:
	chose = ""
	chosen_by = -1
	requested = ""
	requested_sent = ""
	vote.clear()
	votes_told = PackedByteArray()


## Puts this run at `resumed`, a state of the same plan (#3206): at the shaft
## choice still due when it has one, as after the escape that led there.
func stand_at(resumed: RunState) -> void:
	state = resumed
	shaft = CoopShaftChoice.new(state, is_host)
	escape_taken = state.needs_choice()
	_clear_choice()


## Starts this run's level that a co-op game now flies (#2413): the escape and
## the shaft of the level before are spent. A solo run clears them when the
## ended session moves it on (`after_session`), which a co-op level never
## calls, so without this the next level's escape offered no shafts and its
## end flew the same level again instead of going home or deeper.
func begin_level() -> void:
	escape_taken = false
	_clear_choice()
