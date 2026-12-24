extends RefCounted

## The other players' ships as one player's co-op view gets them (#2306,
## MP-10, MP-2): `NetOthers` copies every ship but the player's own after each
## local tick, where the predicted sim has it (#2964), with each pilot's head and held map, and `OtherShipsView` draws
## them blended between the last two ticks. The networked test runs a host and
## three predicting bot clients over real ENet sockets on 127.0.0.1, bounded by
## `TIME_LIMIT_MSEC`, and draws client 0's view of the other two.

const SHIP: String = "res://data/ships/default_ship.json"
const SEED: int = 2306
const PLAYERS: int = 3
const TICKS: int = 240
const TIME_LIMIT_MSEC: int = 30000


## Thrusts and turns by the tick alone, a different turn per ship.
class CrewPilot:
	extends ShipInputSource
	var turn: int = 0

	func _init(p_turn: int) -> void:
		turn = p_turn

	func next_input(tick: int) -> ShipInput:
		var thrust: int = ShipInput.SCALE if tick % 120 < 80 else 0
		return ShipInput.new(Vector3i(0, 0, -thrust), Vector3i(0, turn, 0), false, false, false)


func _sim() -> Sim:
	var sim: Sim = Sim.new(SEED, PLAYERS)
	sim.equip(LocalSession.load_tuning(SHIP).loadout)
	for ship: int in PLAYERS:
		sim.set_start_pose(ship, Vector3(ship * 15.0 - 15.0, 0.0, 0.0), Basis.IDENTITY)
	return sim


func test_every_ship_but_the_own_is_copied_with_its_head() -> String:
	var sim: Sim = _sim()
	var heads: NetHeads = NetHeads.new()
	heads.take(2, 6, Vector3.LEFT, true)
	var others: NetOthers = NetOthers.new()
	others.take(sim, 1, heads)
	if others.ships != [0, 2]:
		return "copied ships %s, expected [0, 2]" % [others.ships]
	if others.previous()[1].position != sim.ships[2].position:
		return "the first take should give the same previous and current"
	if others.heads() != [Vector3.FORWARD, Vector3.LEFT] or others.maps() != [false, true]:
		return "heads %s, maps %s" % [others.heads(), others.maps()]
	var start: Vector3 = sim.ships[2].position
	var inputs: Array[ShipInput] = []
	for ship: int in PLAYERS:
		inputs.append(ShipInput.new(Vector3i(0, 0, -ShipInput.SCALE), Vector3i.ZERO, false, false, false))
	sim.step(inputs)
	others.take(sim, 1, heads)
	if others.previous()[1].position != start or others.current()[1].position != sim.ships[2].position:
		return "after a tick previous is %s and current %s" % [others.previous()[1].position,
				others.current()[1].position]
	others.current()[1].position = Vector3(99, 99, 99)
	if sim.ships[2].position == Vector3(99, 99, 99):
		return "changing a handed copy reached the sim"
	return ""


func test_a_bot_client_draws_the_two_other_ships_smoothly() -> String:
	var host: NetHost = NetHost.new(_sim(), "host")
	if host.start() != OK:
		return "the host could not open a port on 127.0.0.1"
	var looks: Array[Vector3] = [Vector3(0, 0, -1), Vector3(-0.6, 0.1, -1).normalized(),
			Vector3(0.5, -0.2, -1).normalized()]
	var clients: Array[NetClient] = []
	for i: int in PLAYERS:
		var client: NetClient = NetClient.new(_sim(), CrewPilot.new(120 * (i + 1)), "bot-%d" % i)
		client.enable_prediction()
		var look: Vector3 = looks[i]
		client.heads.source = func() -> Vector3: return look
		var holds_map: bool = i == 2
		client.heads.map_source = func() -> bool: return holds_map
		if client.connect_to(host.port) != OK:
			return "bot %d could not start connecting: %s" % [i, client.error]
		clients.append(client)
	var others: NetOthers = NetOthers.new()
	others.follow(clients[0])
	others.take(clients[0].sim, 0, clients[0].heads)
	var problem: String = ""
	if not _run(host, clients, others):
		problem = "%d local ticks did not finish in time (host at %d)" % [TICKS, host.sim.tick]
	for i: int in PLAYERS:
		if problem.is_empty() and not clients[i].error.is_empty():
			problem = "bot %d reported: %s" % [i, clients[i].error]
		if problem.is_empty() and not clients[i].desyncs.is_empty():
			problem = "bot %d desynced: %s" % [i, clients[i].desyncs]
	if problem.is_empty():
		problem = _check_guessed(others, clients[0])
	if problem.is_empty():
		problem = _check_drawn(others, looks)
	for client: NetClient in clients:
		client.stop()
	host.stop()
	return problem


## Bot 0's view of bots 1 and 2: each where its copies blend, its pilot
## looking the way that bot looks, bot 2's map up.
func _check_drawn(others: NetOthers, looks: Array[Vector3]) -> String:
	if others.ships != [1, 2]:
		return "bot 0 has ships %s as the others" % [others.ships]
	var view: OtherShipsView = OtherShipsView.new()
	view.crew = true
	var previous: Array[ShipState] = others.previous()
	var current: Array[ShipState] = others.current()
	view.show_ships(previous, current, 0.5, others.heads(), others.maps())
	var problem: String = ""
	if view.shown() != 2:
		problem = "%d ships drawn, expected 2" % view.shown()
	for index: int in 2:
		if problem != "":
			break
		var model: ShipModel = view.models()[index]
		var expected: Transform3D = OtherShipsView.pose_between(previous[index], current[index], 0.5)
		if not model.transform.is_equal_approx(expected):
			problem = "ship %d drawn at %s, blended it is at %s" % [others.ships[index], model.transform.origin,
					expected.origin]
		elif current[index].position.distance_to(previous[index].position) > current[index].max_speed * ShipState.TICK_DT + 0.01:
			problem = "ship %d jumped %s m in a tick" % [others.ships[index],
					current[index].position.distance_to(previous[index].position)]
		var marks: CrewMarks = view.crew_of(index)
		var ship: int = others.ships[index]
		if problem == "" and marks.facing().distance_to(looks[ship]) > 0.001:
			problem = "pilot %d looks %s, its bot looks %s" % [ship, marks.facing(), looks[ship]]
		if problem == "" and marks.held_map().visible != (ship == 2):
			problem = "pilot %d's map shown %s" % [ship, marks.held_map().visible]
		if problem == "" and not marks.headlight().visible:
			problem = "ship %d's headlight is dark" % ship
	view.free()
	return problem


## The copies are near the predicted sim's ships, where the own ship meets them,
## and not a round trip behind; what is left between them is a correction still
## being taken (#2964, decision record 0021).
func _check_guessed(others: NetOthers, client: NetClient) -> String:
	var current: Array[ShipState] = others.current()
	for index: int in others.ships.size():
		var guess: ShipState = client.prediction.predicted.ships[others.ships[index]]
		if current[index].position.distance_to(guess.position) > OtherShipGlide.DEFAULTS["at_once_m"]:
			return "ship %d drawn at %s, the predicted sim has it at %s" % [others.ships[index],
					current[index].position, guess.position]
		if current[index].velocity != guess.velocity:
			return "ship %d drawn at %s m/s, the predicted sim has %s" % [others.ships[index],
					current[index].velocity, guess.velocity]
	return ""


## A guess that a teammate is lost, or hurt, is not shown before the agreed game
## has it; where the ship is comes from the guess.
func test_a_teammate_is_never_shown_lost_on_a_guess() -> String:
	var client: NetClient = NetClient.new(_sim())
	var guess: Sim = client.enable_prediction().predicted
	client.own_ship = 1
	var others: NetOthers = NetOthers.new()
	others.take(client.sim, 1, client.heads)
	others.before_tick(client)
	guess.ships[0].hull = 0.0
	guess.ships[2].escaped = true
	guess.ships[2].position += Vector3(0.2, 0.0, 0.0)
	others.after_tick(client)
	var shown: Array[ShipState] = others.current()
	if shown[0].is_destroyed() or shown[1].escaped:
		return "a teammate is shown lost on a guess"
	if shown[1].position != guess.ships[2].position:
		return "ship 2 is drawn at %s, guessed at %s" % [shown[1].position, guess.ships[2].position]
	client.sim.ships[0].hull = 0.0
	others.before_tick(client)
	others.after_tick(client)
	return "" if others.current()[0].is_destroyed() else "an agreed loss is not shown"


## A teammate faces the way the guess has them, not the way the agreed game had them
## a round trip ago; a turn the host's answer makes is glided over and then done.
func test_a_teammate_is_drawn_turned_as_the_guess_has_them() -> String:
	var client: NetClient = NetClient.new(_sim())
	var guess: Sim = client.enable_prediction().predicted
	client.own_ship = 1
	var others: NetOthers = NetOthers.new()
	others.take(client.sim, 1, client.heads)
	others.before_tick(client)
	guess.ships[2].orientation = Basis(Vector3.UP, 0.5)
	others.after_tick(client)
	if others.current()[1].orientation != guess.ships[2].orientation:
		return "ship 2 is drawn turned %s, guessed %s, agreed %s" % [others.current()[1].orientation,
				guess.ships[2].orientation, client.sim.ships[2].orientation]
	guess.ships[2].orientation = Basis(Vector3.UP, 1.0)
	others.before_tick(client)
	others.after_tick(client)
	if others.current()[1].orientation.is_equal_approx(guess.ships[2].orientation):
		return "a correction turned ship 2 in one tick"
	for tick: int in ceili(OtherShipGlide.DEFAULTS["take_seconds"] / ShipState.TICK_DT):
		others.before_tick(client)
		others.after_tick(client)
	if others.current()[1].orientation != guess.ships[2].orientation:
		return "with nothing left to glide ship 2 is drawn turned %s, guessed %s" % [
				others.current()[1].orientation, guess.ships[2].orientation]
	return ""


## Polls everything until bot 0 has flown its local ticks; bot 0's
## `others` draws the others with each.
func _run(host: NetHost, clients: Array[NetClient], others: NetOthers) -> bool:
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	while clients[0].prediction.local_tick < TICKS:
		if Time.get_ticks_msec() > deadline:
			return false
		var progress: int = host.poll(1000 / NetMeter.TICKS_PER_SECOND)
		for i: int in clients.size():
			progress += clients[i].poll()
			while _fly(clients[i], others if i == 0 else null):
				progress += 1
		if progress == 0:
			OS.delay_usec(100)
	return true


static func _fly(client: NetClient, others: NetOthers) -> bool:
	if others != null:
		others.before_tick(client)
	var flown: bool = client.tick_local()
	if flown and others != null:
		others.after_tick(client)
	return flown
