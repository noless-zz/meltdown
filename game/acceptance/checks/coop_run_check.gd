extends RefCounted

## The `coop_run` check (#2391, RUN-1, MP-1, MP-2, decision record 0005): a
## co-op run goes on to one shared shaft choice and both pilots fly level 2.
## In `suites/m5.json`:
##
##     {"id": "coop_run", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "coop_escape_board", "coop_votes_look", "coop_run", "coop_run_counts"]}
##
## After the replay a host and a bot joiner (`AcceptanceCoopRunPair`) launch
## the team's run at the step's run seed and fly level 1 in-process. Both
## escape it: the scene's own escape screen must list what the team banks and
## each pilot's haul and say that the press leads to the shafts (#2999, #3114).
## The press opens the scene's shaft panel on the host's run, which plays its
## dig and must list the offer the bot was given; one screenshot is saved of
## the shared offer. A pressed through the panel votes for the highlighted shaft
## (#3151): the panel stays open, with "P1" on that card and the seconds left
## (#3155), and takes nothing for `ALONE_FRAMES`. The bot then votes for another
## shaft, so the shaft taken must be the one drawn by lot, and the panel says so
## with both votes on their cards (`coop_votes_look` takes the pictures), over the start of level 2 and no longer than its time; both fly level 2 with the run's level seed, its depth and the shaft's
## robot scale (#2933) and its robots for two ships (#3019), the bot on the ship it flew before and each game with both
## ships' own utility modules (#2994) and salvage slots (#3250), and the larger crew's extra seconds of meltdown (#3251). The escape screen of level 2 must also list
## what the team kept from level 1. Screenshots are
## skipped on a headless display; how the shared panel reads to the joiner stays
## a headset check (G5).

const CHECK: String = "coop_run"
## The check before this one, on the same panel.
const VOTES_CHECK: String = "coop_votes_look"
## Where the two games are kept from the frame work to the judge.
const PAIR: String = "coop_run_pair"
const SHIP_CHECK: GDScript = preload("res://acceptance/checks/fitting_ship_check.gd")
## The dig before the panel is a few seconds; 30 s of frames is ample.
const WAIT_FRAMES: int = 1800
## Frames each scripted press or release is held.
const HOLD_FRAMES: int = 3
## Half a second in which the host's vote alone must take nothing.
const ALONE_FRAMES: int = 30
## What each pilot has fitted (#2994).
const HOST_MODULES: Array[String] = ["wide_radar", "aim_assist"]
const BOT_MODULES: Array[String] = ["mine_scanner"]
## The salvage slots each pilot's own Cargo Riggers add (#3250).
const SLOTS: Array[int] = [0, 2]
## The seconds each pilot's own Reactor Hands would add to the meltdown (#3251).
const SECONDS: Array[int] = [5, 10]
## What the host's pilot takes out of each level, for the escape screen (#2999).
const HAUL: Dictionary = {"scrap_alloy": 3}


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


## In steps with drawn frames between, so the offer's picture has its cards and words (#3204).
static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.begin(CHECK, runner, frames)
	var destroyed: DestroyedWiring = runner.main.get("destroyed") as DestroyedWiring
	if base.problem == "" and destroyed == null:
		base.problem = "the scene has no escape screen"
	if base.problem != "":
		return
	var pair: AcceptanceCoopRunPair = AcceptanceCoopRunPair.new()
	pair.host_modules = HOST_MODULES.duplicate()
	pair.bot_modules = BOT_MODULES.duplicate()
	pair.host_slots = SLOTS[0]
	pair.bot_slots = SLOTS[1]
	pair.host_seconds = SECONDS[0]
	pair.bot_seconds = SECONDS[1]
	frames.results[PAIR] = pair
	frames.on_end(func() -> void: _close(runner, frames))
	var steps: Array[Callable] = AcceptancePicture.show_and_take(base, SHIP_CHECK.SHOT_FOLDER, "%s_coop_offer.png" % step.id,
		"screenshot_offer", _open.bind(base, destroyed, pair, step.run_seed))
	steps.append(_vote_and_fly.bind(base, destroyed, pair))
	base.run_after(VOTES_CHECK, frames, steps)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	_close(runner, runner.frame_hook())  # The checks after this one host games of their own.
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## Ends both games and closes the panel, once.
static func _close(runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	if frames == null or not frames.results.has(PAIR):
		return
	var destroyed: DestroyedWiring = runner.main.get("destroyed") as DestroyedWiring
	destroyed.reset()  # Closes the panel too.
	destroyed.escape.in_coop = false
	destroyed.escape.coop_run = null
	(frames.results[PAIR] as AcceptanceCoopRunPair).stop()
	frames.results.erase(PAIR)


## Both pilots escape level 1 and the host's panel shows the offer; "" or what is wrong.
static func _open(base: AcceptanceDrawnBase, destroyed: DestroyedWiring, pair: AcceptanceCoopRunPair, run_seed: int) -> String:
	var wrong: String = pair.start(run_seed)
	if wrong != "":
		return wrong
	pair.bear_long_frames()
	var runner: AcceptanceRunner = base.runner
	var choice: ShaftChoiceWiring = destroyed.escape.choice
	var team: CoopRun = pair.host.coop_run
	var ended: LocalSession = _escaped()
	wrong = _escape_words(runner, destroyed, team, ended, "escape_words", base.measured)
	if wrong != "":
		return wrong
	_end_frame(runner, destroyed, ended, false)  # Only a press after a release counts.
	_end_frame(runner, destroyed, ended, true)
	if not choice.is_open():
		return "the host's escape from level 1 opened no shaft panel"
	var bot_offer: Array[String] = pair.bot.coop_run.escape_for_choice({})
	var waited: int = 0
	while not choice.choosing() and waited < WAIT_FRAMES:
		_frame(choice, team, _head(base), false, pair)
		waited += 1
	if not choice.choosing():
		return "the shaft panel never showed after the dig"
	var offered: Array[String] = choice.model.kinds.slice(0, choice.model.shaft_count)
	base.measured["offered"] = ",".join(offered)
	base.measured["bot_offered"] = ",".join(bot_offer)
	if offered.is_empty() or offered != bot_offer:
		return "the host's panel lists %s, the bot was offered %s" % [offered, bot_offer]
	return ""


## The two votes on the open panel, then level 2; "" or what is wrong.
static func _vote_and_fly(base: AcceptanceDrawnBase, destroyed: DestroyedWiring, pair: AcceptanceCoopRunPair) -> String:
	var runner: AcceptanceRunner = base.runner
	var measurements: Dictionary = base.measured
	var choice: ShaftChoiceWiring = destroyed.escape.choice
	var head: Transform3D = _head(base)
	var team: CoopRun = pair.host.coop_run
	var offered: Array[String] = choice.model.kinds.slice(0, choice.model.shaft_count)
	for i: int in HOLD_FRAMES:
		_frame(choice, team, head, false, pair)
	var wrong: String = _vote(choice, team, head, pair, offered, measurements)
	if wrong != "":
		return wrong
	var picks: Dictionary = choice.look["picks"]
	var problem: String = pair.move_on()
	if problem != "":
		return problem
	var seed: int = pair.host.coop_run.state.current_level_seed()
	measurements["level_two_seed"] = seed
	if pair.host.level_seed != seed or pair.bot.level_seed != seed or pair.bot.level_index != 1:
		return "level 2 flies seed %d on the host and %d on the bot, the run's is %d" % [
			pair.host.level_seed, pair.bot.level_seed, seed]
	measurements["level_two_source"] = pair.host.level_path()
	var source: String = SeedSource.for_ships(team.level_source(), 2)  # The team's robots (COOP-1, #3019).
	if pair.host.level_path() != source or pair.bot.level_path() != source:
		return "level 2 is %s on the host and %s on the bot, the shaft's is %s" % [
			pair.host.level_path(), pair.bot.level_path(), source]
	if pair.bot.coop.client.own_ship != 1:
		return "the bot flies ship %d on level 2" % pair.bot.coop.client.own_ship
	for flight: CoopFlight in [pair.host, pair.bot]:
		var ships: Array[ShipState] = flight.coop.sim().ships
		var reactor: ReactorState = flight.coop.sim().reactor
		if reactor == null or reactor.crew_seconds != SECONDS.max():
			return "level 2's meltdown has %s extra seconds, not the larger crew's %d" % [
				reactor.crew_seconds if reactor != null else "no reactor and no", SECONDS.max()]
		for index: int in ships.size():
			var fitted: Array[String] = HOST_MODULES if index == 0 else BOT_MODULES
			if ships[index].utility_slots.filter(func(id: String) -> bool: return id != "") != fitted:
				return "ship %d flies level 2 with the modules %s, fitted with %s" % [
					index, ships[index].utility_slots, fitted]
			if ships[index].hold_capacity != ShipState.HOLD_CAPACITY + SLOTS[index]:
				return "ship %d flies level 2 with room for %d parts" % [index, ships[index].hold_capacity]
	if not choice.naming():
		return "the panel closed before its time, on level 2's start"
	for i: int in ceili(float(picks["taken_seconds"]) / ShipState.TICK_DT) + 1:
		_frame(choice, pair.host.coop_run, head, false, pair)
	if choice.is_open():
		return "the panel still says how it was taken after %s s" % picks["taken_seconds"]
	wrong = _escape_words(runner, destroyed, pair.host.coop_run, _escaped(), "escape_words_level_two", measurements)
	if wrong != "":
		return wrong
	base.summary = "both voted from %s, the team took %s by lot, and both fly level 2 at seed %d" % [
		offered, measurements["chosen"], seed]
	return ""


## Where the pilot's head is, for the panel.
static func _head(base: AcceptanceDrawnBase) -> Transform3D:
	return RigViews.head_point(base.runner.main.get("head_recentre") as HeadRecentre)


## The host votes on the panel and then the bot for another shaft of `offered`; ""
## once the one drawn between them is taken and the panel shows it, or what is wrong (#3151).
static func _vote(choice: ShaftChoiceWiring, team: CoopRun, head: Transform3D, pair: AcceptanceCoopRunPair,
		offered: Array[String], measurements: Dictionary) -> String:
	var own: String = choice.model.selected()
	var taken: bool = _frame(choice, team, head, true, pair)
	for i: int in ALONE_FRAMES:
		taken = _frame(choice, team, head, false, pair) or taken
	var picks: Dictionary = choice.look["picks"]
	var votes: ShaftPanelVotes = choice.panel.votes()
	measurements["voted_text"] = choice.panel.pick_text()
	measurements["seconds_text"] = votes.seconds_text()
	if taken or team.chose != "" or team.requested != own or measurements["voted_text"] != picks["own_text"]:
		return "after A on %s the panel says \"%s\" and the team's shaft is \"%s\"" % [own, measurements["voted_text"], team.chose]
	if votes.texts_on(offered.find(own)) != PackedStringArray(["P1"]) or team.vote.seconds_left < 1 \
			or votes.seconds_text() != str(picks["seconds_text"]).replace(ShaftPanelPicks.SECONDS, str(team.vote.seconds_left)):
		return "after A on %s its card reads %s and the time \"%s\", with %d s left" % [own, votes.texts_on(offered.find(own)),
			votes.seconds_text(), team.vote.seconds_left]
	var other: String = offered[1] if own == offered[0] else offered[0]
	pair.bot.coop_run.choose(other)
	var waited: int = 0
	while not taken and waited < WAIT_FRAMES:
		taken = _frame(choice, team, head, false, pair)
		waited += 1
		OS.delay_msec(1)
	var equal: Array[String] = offered.filter(func(kind: String) -> bool: return kind == own or kind == other)
	var drawn: String = CoopShaftVote.draw(equal, team.state.plan.run_seed, team.state.level_index)
	measurements["votes"] = "%s, %s" % [own, other]
	measurements["chosen"] = team.chose
	if not taken or choice.choosing() or team.chose != drawn or not team.vote.tied:
		return "the votes %s took \"%s\", the lot is %s" % [measurements["votes"], team.chose, drawn]
	var said: String = choice.panel.pick_text()
	measurements["picked_text"] = said
	if said != picks["lot_text"] or choice.model.selected() != team.chose:
		return "the panel says \"%s\" on %s after %s was drawn" % [said, choice.model.selected(), team.chose]
	var on_cards: Array[PackedStringArray] = [votes.texts_on(offered.find(own)), votes.texts_on(offered.find(other))]
	measurements["votes_on_cards"] = str(on_cards)
	if on_cards != [PackedStringArray(["P1"]), PackedStringArray(["P2"])] or votes.seconds_text() != "":
		return "after both votes the cards read %s and the time \"%s\"" % [on_cards, votes.seconds_text()]
	return ""


## Shows the scene's escape screen for `ended`, a level of `team`'s run that is
## not its last, until its prompt; "" or what is wrong with its words (#2999).
static func _escape_words(runner: AcceptanceRunner, destroyed: DestroyedWiring, team: CoopRun, ended: LocalSession,
		measured_as: String, measurements: Dictionary) -> String:
	destroyed.reset()
	var end: EscapeEndWiring = destroyed.escape
	end.in_coop = true
	end.coop_run = team
	var waited: int = 0
	while not end.sequence.prompt_shown() and waited < WAIT_FRAMES:
		_end_frame(runner, destroyed, ended, false)
		waited += 1
	if end.screen == null or not end.screen.prompt_visible():
		return "the escape screen never offered its press"
	var read: String = end.screen.lists_text()
	var prompt: String = end.screen.prompt_text()
	measurements[measured_as] = "%s / %s" % [read.replace("\n", " / "), prompt]
	var want: String = end.lists.pilot_text(HAUL, [HAUL, {}] as Array[Dictionary], [0, 0] as Array[int], 0)
	if team.state.level_index > 0:
		want += "\n" + end.lists.kept_text(HAUL)
	if read != want:
		return "on level %d the escape screen lists \"%s\", not \"%s\"" % [team.state.current_depth(), read, want]
	if prompt != end.lists.shaft_prompt(true, destroyed.aiming.hand()):
		return "the escape screen says \"%s\" though the press leads to the shafts" % prompt
	return ""


## One frame of the scene's end screens over `ended`, with A `pressed` or not.
static func _end_frame(runner: AcceptanceRunner, destroyed: DestroyedWiring, ended: LocalSession, pressed: bool) -> void:
	destroyed.read_buttons({destroyed.restart_button(): pressed})
	destroyed.update(ended, ShipState.TICK_DT, runner.main.get("head_recentre") as HeadRecentre, true)


## A two-ship level both ships have escaped, the first with `HAUL`. It stands in
## for the pair's own game, which must go on unharmed to level 2.
static func _escaped() -> LocalSession:
	var session: LocalSession = LocalSession.new()
	session.fly_ships(Replay.new(1, 2), [ShipInputSource.new()] as Array[ShipInputSource])
	session.sim.collected.merge(HAUL)
	session.sim.ships[0].taken.merge(HAUL)
	for ship: ShipState in session.sim.ships:
		ship.escaped = true
	return session


## One frame of both pilots, with A `pressed` on the open panel or not; true when it took a shaft.
static func _frame(choice: ShaftChoiceWiring, team: CoopRun, head: Transform3D, pressed: bool,
		pair: AcceptanceCoopRunPair) -> bool:
	var values: Dictionary = ControllerSampler.idle_values()
	if pressed:
		values["buttons"] = {DestroyedWiring.RESTART_BUTTON: true}
	choice.read(values)
	CoopNextLevel.follow(pair.host)
	CoopNextLevel.follow(pair.bot)
	var taken: bool = choice.update(team, false, head, false, ShipState.TICK_DT)
	pair.tick()
	return taken
