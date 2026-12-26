extends RefCounted

## What the look-ahead of a co-op headset costs and how soon it is right again
## (#3104, PRF-9, MP-6): `ClientPrediction` flies the agreed game again a few ticks
## at a time. The costs are counted in ticks, so a slow machine fails nothing.

const LEVEL_SEED: int = 23
## 150 ms one way.
const LEAD: int = 20
const SECOND: int = 60
## Before #3104 a second at this lead flew 1200 ticks again.
const MOST_A_SECOND: int = 400
const MOST_A_TICK: int = 6
## Ticks from the answer that shows a wrong guess until it is put right: one
## too small to begin again for waits for the copy being flown, and then for its own.
const MOST_LATE: int = 7
## The same for a teammate who turned off: what was being flown is begun again.
const MOST_LATE_FOR_A_TURN: int = 4
## The tick on which the teammate turns off.
const TURNS_AT: int = 30


## Two ships in a generated level: the game the host agrees, what the headset of
## ship 0 predicts `lead` ticks ahead, and the game as it will really be there.
class Game:
	extends RefCounted
	var agreed: Sim
	var truth: Sim
	var prediction: ClientPrediction

	func _init(header: Replay, lead: int) -> void:
		agreed = header.run()
		truth = header.run()
		prediction = ClientPrediction.new(agreed)
		prediction.own_ship = 0
		for i: int in lead:
			fly()

	static func inputs(tick: int) -> Array[ShipInput]:
		var own: ShipInput = ShipInput.new(Vector3i(300 - tick * 7 % 600, 0, -400), Vector3i(0, tick % 50 * 10, 0))
		var mate: ShipInput = ShipInput.new(Vector3i(0, 0, -500) if tick < TURNS_AT else Vector3i(800, 0, 0))
		return [own, mate]

	## The own ship's next tick, after a poll in which nothing came.
	func fly() -> void:
		prediction.fly_again()
		var tick: int = prediction.local_tick
		prediction.apply_own(inputs(tick)[0])
		while truth.tick <= tick:
			truth.step(inputs(truth.tick))

	## The host's answer for the next `ticks` ticks, in one go.
	func answer(ticks: int = 1) -> void:
		for i: int in ticks:
			agreed.step(inputs(agreed.tick))
		prediction.on_agreed(agreed, inputs(agreed.tick - 1))

	func right() -> bool:
		return prediction.predicted.tick == truth.tick and prediction.predicted.state_hash() == truth.state_hash()


static var _header: Replay = null


static func _game(lead: int) -> Game:
	if _header == null:
		var problem: Array[String] = []
		_header = ServerMain.header_for(LEVEL_SEED, 2, problem, RunLevelRules.load_files())
	return Game.new(_header, lead)


func test_a_second_at_a_lead_of_20_flies_a_third_of_the_ticks_again() -> String:
	var game: Game = _game(LEAD)
	var most: int = 0
	for tick: int in SECOND:
		var before: int = game.prediction.reflown
		game.answer()
		game.fly()
		most = maxi(most, game.prediction.reflown - before)
	if game.prediction.reflown > MOST_A_SECOND or most > MOST_A_TICK:
		return "%d ticks were flown again in a second, %d in one tick" % [game.prediction.reflown, most]
	return "" if game.prediction.reflown > 0 else "nothing was flown again"


func test_a_wrong_guess_is_put_right_within_a_few_ticks() -> String:
	# Each start puts the answer that matters at another place in the round of copies.
	for lead: int in range(LEAD - 3, LEAD + 1):
		var game: Game = _game(lead)
		while game.agreed.tick <= TURNS_AT:
			game.answer()
			if game.agreed.tick <= TURNS_AT:
				game.fly()
		var late: int = 0
		while not game.right() and late <= MOST_LATE_FOR_A_TURN:
			game.fly()
			game.answer()
			late += 1
		if late > MOST_LATE_FOR_A_TURN:
			return "a lead of %d was right again after %d ticks" % [lead, late]
	return ""


func test_a_short_lead_is_put_right_by_the_answer_itself() -> String:
	var game: Game = _game(3)
	while game.agreed.tick <= TURNS_AT:
		game.fly()
		game.answer()
	return "" if game.right() else "a lead of 3 is still wrong after the answer"


## A lost packet: no answer comes for a while, but the last one is still taken in.
func test_the_answer_is_taken_in_while_no_other_comes() -> String:
	var game: Game = _game(LEAD)
	game.answer(TURNS_AT - LEAD)
	while game.prediction.local_tick < TURNS_AT + LEAD:
		game.fly()
	game.answer(TURNS_AT + 1 - game.agreed.tick)
	for tick: int in MOST_LATE:
		game.fly()
	return "" if game.right() else "the guess is still wrong after %d ticks without an answer" % MOST_LATE


## The host flew on without this player (#2928) while an answer was being flown.
func test_an_agreed_game_that_overtakes_is_shown_at_once() -> String:
	var game: Game = _game(LEAD)
	game.answer()
	game.answer(LEAD + 10)
	var predicted: Sim = game.prediction.predicted
	if predicted.tick != game.agreed.tick or predicted.state_hash() != game.agreed.state_hash():
		return "the agreed game is at tick %d, shown is tick %d" % [game.agreed.tick, predicted.tick]
	game.fly()
	return "" if game.right() else "the next tick was not flown from there"


## The host's state (#2931) replaces what was being flown again.
func test_a_taken_state_is_not_overwritten_by_an_older_answer() -> String:
	var game: Game = _game(LEAD)
	game.answer()
	for sim: Sim in [game.agreed, game.truth] as Array[Sim]:
		sim.ships[0].hull = 42.0
	game.prediction.restart(game.agreed, 0)
	var hull: float = game.prediction.predicted.ships[0].hull
	for tick: int in MOST_LATE:
		game.fly()
	return "" if hull == game.prediction.predicted.ships[0].hull and hull <= 42.0 \
			else "the hull went from %.1f to %.1f" % [hull, game.prediction.predicted.ships[0].hull]


## `LateEvents` tells by this whether a hit it showed was taken back.
func test_the_events_of_the_guess_change_with_it() -> String:
	var agreed: Sim = Sim.new(1, 2)
	var prediction: ClientPrediction = ClientPrediction.new(agreed)
	prediction.own_ship = 0
	var burn: ShipInput = ShipInput.new(Vector3i(0, 0, -1000))
	burn.afterburner = true
	prediction.apply_own(ShipInput.new())
	prediction.apply_own(burn)
	var held: Array[SimEvent] = prediction.own_events_after(0)
	if held.size() != 1 or not prediction.own_events_after(2).is_empty():
		return "one burn on tick 2 is held as %d events, %d after it" % [held.size(), prediction.own_events_after(2).size()]
	# The host had the burn on the first tick already, so on the second it only goes on.
	var applied: Array[ShipInput] = [burn, ShipInput.new()]
	agreed.step(applied)
	prediction.on_agreed(agreed, applied)
	return "" if prediction.own_events_after(0).is_empty() else "the event that was taken back is still held"


## The agreed game, the one shown and the one being flown again share nothing that changes.
func test_no_game_is_moved_by_another() -> String:
	var game: Game = _game(LEAD)
	for tick: int in SECOND:
		var shown: int = game.prediction.predicted.state_hash()
		game.agreed.step(Game.inputs(game.agreed.tick))
		if game.prediction.predicted.state_hash() != shown:
			return "the agreed tick %d changed what is shown" % game.agreed.tick
		var agreed: int = game.agreed.state_hash()
		game.prediction.on_agreed(game.agreed, Game.inputs(game.agreed.tick - 1))
		game.fly()
		if game.agreed.state_hash() != agreed:
			return "flying ahead of tick %d changed the agreed game" % game.agreed.tick
	return ""
