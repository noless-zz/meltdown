class_name EscapeEndWiring
extends RefCounted

## Joins an escaped run to its end screen (#751, RUN-3, RUN-7, CMF-8): once the
## session's outcome is `ESCAPED` the view fades dark, `ESCAPED` and the
## meltdown time left show, and after the hold a fresh press of the restart
## button flies the level again. `DestroyedWiring` calls it, so `main.gd`'s
## one `if destroyed.update(...): restart_level()` covers both ends of a run.
##
## The timing is the destroyed ship's own `DestroyedSequence`, fed "no hull
## left" while the run is escaped: the same fade, hold, release-then-press and
## fade back in, with the times from `escape_screen.json`. It sits beside
## `main.gd` because it reads the `net/` session; it reads the outcome and a
## copy of the reactor only, and the restart is answered to `main.gd` (MP-2).
##
## In a run with shafts, the press after a level that is not the last opens the
## shaft panel (`ShaftChoiceWiring`, #990) instead of answering the restart:
## the view stays dark, and the restart is answered when a shaft is confirmed.
##
## In a run the screen lists what the level banks on the press and the miners
## brought out, from copies of the sim's counts (#1376, MP-2); in co-op, after
## the team's banked row, what each pilot took and brought out (#3017), and from
## the second level on what the team's earlier escapes kept (#2999), or has kept since
## the launch when a kept run is flown on (#3237). When the press
## ends the run (its last level won) the prompt names the base, as
## `DestroyedWiring` tells it through `to_base`; when it opens the shaft panel
## the prompt says that (#3114). Any other press flies again, as its words say.
##
## In co-op all of it is read from the game every headset agrees on (#3025,
## `PodWait.agreed`), never the one flown ahead by guess: an escape the host
## takes back starts nothing, and the screen lists what is banked.
##
## In co-op the press is one of the team's (#3152, decision record 0024): the screen
## stays until `team` lets this pilot go on, with the others and also without a press.
## Meanwhile the prompt says who is ready, who is waited for and how long (#3156).

var look: Dictionary = EscapeScreenLook.load_file()
var sequence: DestroyedSequence = DestroyedSequence.new(EscapeScreenLook.times(look))
## Under the rig origin once `attach` has run, null before.
var screen: EscapeScreen = null
## The run being flown (#989), or null for a single level. Read only to say
## that escaping its last level wins the run, and handed to the shaft choice;
## `LevelStart` moves it on.
var run: RunWiring = null
## Set each frame by `LevelChange` (#2391): whether a co-op level is flown, and
## its run (`CoopRun`, null for a co-op level of no run). While a co-op level
## is flown its run stands in for `run`, which waits as it is.
var in_coop: bool = false
var coop_run: RunWiring = null
## Set likewise: who of the team has pressed (`CoopEscapeTogether`); null outside co-op.
var team: CoopEscapeReady = null
## The prompt's words while the team gets ready.
var team_words: EscapeScreenTeam = EscapeScreenTeam.load_file()
var choice: ShaftChoiceWiring = ShaftChoiceWiring.new()
## The end screens' list words, shared with the destroyed screen (#1376).
var lists: EndScreenLists = EndScreenLists.load_shipped()
## Set by `DestroyedWiring` each frame: the press ends the run and opens the base.
var to_base: bool = false
## The lists the screen was last told to show; read where there is no screen node.
var lists_shown: String = ""


## Hangs the screen under `rig`. Calling it again adds nothing.
func attach(rig: Node3D) -> void:
	choice.attach(rig)
	if screen != null or rig == null:
		return
	screen = EscapeScreen.new(look, lists)
	rig.add_child(screen)


## Once per frame, after the dev menu, with the sampled `values`: the shaft
## panel takes them while it is open (#990).
func read(values: Dictionary) -> Dictionary:
	return choice.read(values)


## Once per frame after the ticks, with the screen's place `head_point`.
## Holds still while the session is paused. Returns true on the frame the
## level should restart.
func update(session: LocalSession, delta_seconds: float, restart_held: bool, head_point: Transform3D,
		xr_running: bool) -> bool:
	var flying: RunWiring = flown()
	if choice.is_open():
		return choice.update(flying, session.paused, head_point, xr_running, delta_seconds)
	var escaped: bool = PodWait.escaped(session)
	var due: bool = sequence.update(0.0 if escaped else 1.0, 0.0 if session.paused else delta_seconds,
		restart_held)
	if escaped and team != null:
		due = _goes_with_the_team(due)
	lists_shown = banked_lists(session) if escaped and sequence.line_shown() else ""
	if screen != null:
		var rows: Array[Dictionary] = []
		if lists_shown != "":
			rows = banked_rows(session)
		screen.transform = head_point
		var press: String = next_prompt(xr_running)
		var prompt: String = team_prompt(session, press, xr_running)
		screen.size_prompt(0.0 if prompt == press else float(team_words.look[EscapeScreenTeam.FONT_SIZE]))
		screen.show_state(sequence.line_shown(), sequence.prompt_shown(), seconds_left(session), xr_running,
			run_won(), lists_shown, prompt, rows,
			sequence.fade_alpha())
	if due and escaped and leads_to_shafts() \
			and choice.open(flying, PodWait.agreed(session).collected.duplicate(),
				RunLevelEnd.rescued_in(PodWait.agreed(session))):
		return choice.update(flying, session.paused, head_point, xr_running, delta_seconds)
	return due


## Whether this pilot leaves the escape screen on this frame, `pressing` or not (#3152).
func _goes_with_the_team(pressing: bool) -> bool:
	var going: bool = team.goes_on(pressing)
	if going:
		sequence.go_on()
	elif pressing:
		sequence.stay()
	return going


## The run the level belongs to: the co-op run while a co-op level is flown, else `run`.
func flown() -> RunWiring:
	return coop_run if in_coop else run


## True when the press on the escape screen opens the choice of the next shaft.
func leads_to_shafts() -> bool:
	return flown() != null and flown().choice_due_after_escape()


## The prompt that says where the press leads (#3114): the base or the shaft
## choice; "" when it flies the level again and the screen's own words hold.
func next_prompt(xr_running: bool) -> String:
	if to_base:
		return lists.base_prompt(xr_running, choice.aiming.hand())
	return lists.shaft_prompt(xr_running, choice.aiming.hand()) if leads_to_shafts() else ""


## `press`, the prompt that says where a press leads, or in its place how the co-op
## team stands once one of its pilots has pressed (#3156). A pilot whose press
## concerns nobody else, alone in the game or left behind, keeps `press`.
func team_prompt(session: LocalSession, press: String, xr_running: bool) -> String:
	if team == null or team.stand == CoopEscapeReady.Stand.ALONE or team.pilots.size() == 1:
		return press
	var own_ready: bool = team.pressed or team.ready.has(session.own_ship)
	if not own_ready and team.ready.is_empty():
		return press
	var leads: String = press
	if leads == "":
		leads = look["prompt_xr"] if xr_running else look["prompt_flat"]
	return team_words.prompt(team.pilots, team.ready, session.own_ship, own_ready, team.seconds_to_show(), leads)


## True when the escape shown ends the run's last level: the screen says the run is won.
func run_won() -> bool:
	return flown() != null and flown().on_last_level()


## Whether the press after the co-op level `session` leads home (#2999), as
## `HubWiring.open_after` decides it: the team's ships are all lost, or it
## escaped with no shaft to choose, which is the run's last level or no run.
func coop_ends_run(session: LocalSession) -> bool:
	if PodWait.escaped(session):
		return coop_run == null or not (coop_run.escape_taken or coop_run.choice_due_after_escape())
	return RunLevelEnd.ends_level_in(PodWait.agreed(session), PodWait.agreed_hull(session))


## What the escape banks and brings out, from copies of `session`'s counts;
## "" outside a run, where nothing is banked.
func banked_lists(session: LocalSession) -> String:
	var flying: RunWiring = flown()
	if flying == null or flying.state == null:
		return ""
	var level: String = _level_lists(session)
	return "\n".join([level, lists.kept_text(flying.state.banked.duplicate(), kept_told())]) if _lists_kept() else level


func _level_lists(session: LocalSession) -> String:
	var sim: Sim = PodWait.agreed(session)
	if _by_pilot(session):
		return lists.pilot_text(sim.collected.duplicate(), taken_by_ship(sim), miners_by_ship(sim), session.own_ship)
	return lists.escape_text(sim.collected.duplicate(), RunLevelEnd.rescued_in(sim))


## `banked_lists` as the screen's icon rows (#1810); empty outside a run.
func banked_rows(session: LocalSession) -> Array[Dictionary]:
	var flying: RunWiring = flown()
	if flying == null or flying.state == null:
		return []
	var rows: Array[Dictionary] = _level_rows(session, flying)
	if _lists_kept():
		rows.append(lists.kept_row(flying.state.banked.duplicate(), kept_told()))
	return rows


func _level_rows(session: LocalSession, flying: RunWiring) -> Array[Dictionary]:
	var sim: Sim = PodWait.agreed(session)
	var rank: int = rescue_rank(escaped_index(flying))
	if _by_pilot(session):
		return lists.pilot_rows(sim.collected.duplicate(), taken_by_ship(sim), miners_by_ship(sim), session.own_ship,
			rank)
	return lists.escape_rows(sim.collected.duplicate(), RunLevelEnd.rescued_in(sim), rank)


## The index of the level whose escape is shown. For a pilot back from a leave at the
## shaft choice (#3110) `flying` stands one level past it already.
static func escaped_index(flying: RunWiring) -> int:
	return flying.state.level_index - (1 if flying.state.needs_choice() else 0)


## The miners each ship of `sim` brought out, in ship order: what it carries
## if it escaped, else none (`MinerRescue.counted` adds these up).
static func miners_by_ship(sim: Sim) -> Array[int]:
	var out: Array[int] = []
	for ship: int in sim.ships.size():
		out.append(sim.rescue.carried_by(ship) if sim.rescue != null and sim.ships[ship].escaped else 0)
	return out


## Copies of what each ship of `sim` took (`ShipState.taken`), in ship order.
static func taken_by_ship(sim: Sim) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ship: ShipState in sim.ships:
		out.append(ship.taken.duplicate())
	return out


## Whether `session`'s escape is listed by pilot: a co-op level with two or more ships.
func _by_pilot(session: LocalSession) -> bool:
	return in_coop and session.sim.ships.size() > 1


## Whether the escape also lists what earlier escapes kept: past a co-op run's
## first level. A solo escape lists its own level only. Not for a pilot back from a
## leave at the shaft choice (#3110): what the run banked then holds this level too.
func _lists_kept() -> bool:
	return in_coop and coop_run.state.level_index > 0 and not coop_run.state.needs_choice() \
		and kept_told() != EndScreenLists.Kept.LEFT_OUT


## What the end screens call the haul the flown run kept before this level (#3237). A team
## run flown on from a later level counts from its launch: what it kept before is in the
## profiles of those who flew then, so on the level launched on there is nothing to tell.
func kept_told() -> EndScreenLists.Kept:
	var run_on: CoopRun = coop_run as CoopRun if in_coop else null
	if run_on == null or run_on.state == null or run_on.launched_at == 0:
		return EndScreenLists.Kept.EARLIER
	return EndScreenLists.Kept.SINCE_LAUNCH if escaped_index(run_on) > run_on.launched_at \
		else EndScreenLists.Kept.LEFT_OUT


## The rank `CrewRoster` gives a miner brought out of level `level_index` (from
## 0, CRW-4), for the mark beside their count (#2729); 0 when the ranks file
## could not be read, as no rank is saved then.
static func rescue_rank(level_index: int, ranks: CrewRanks = null) -> int:
	var known: CrewRanks = ranks if ranks != null else CrewRanks.shipped()
	return known.for_level(level_index + 1) if known.error == "" else 0


## The meltdown time `session`'s reactor holds, in seconds; 0 without a reactor.
static func seconds_left(session: LocalSession) -> float:
	var reactor: ReactorState = SessionSnapshots.reactor(PodWait.agreed(session).reactor)
	return MeltdownWiring.seconds_left(reactor) if reactor != null else 0.0


## The fade's opacity this frame from the sequence, 0..1; dark while the
## shaft panel is open.
func fade_alpha() -> float:
	return 1.0 if choice.is_open() else sequence.fade_alpha()


## Back to flying with the end screen down and no fade (#917); see `DestroyedWiring.reset`.
func reset() -> void:
	sequence = DestroyedSequence.new(EscapeScreenLook.times(look))
	choice.close()
	lists_shown = ""
	if screen != null:
		screen.visible = false
