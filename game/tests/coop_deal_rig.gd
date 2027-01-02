class_name CoopDealRig
extends RefCounted

## The host's table and three desks of the list two pilots build together (#3335),
## without a network: between them is a line each way on which a message waits until
## a test lets it through, so that anything can cross anything.

## What player 2 gives in `open_list`.
const COILS: Dictionary[String, int] = {"coil": 3}

var lobby: CoopLobby
var table: CoopLobbyDealTable
var desks: Dictionary[int, CoopLobbyDealDesk]
## Player id to what is on its way to the host, and from it.
var up: Dictionary[int, Array]
var down: Dictionary[int, Array]
var now: float
## For `frame`, oldest first: [when it arrives, whether at the host, player id, bytes].
var _on_way: Array[Array] = []


## The largest side there can be with the names the game has, `mark` coils on it.
static func full_side(mark: int = 1) -> CoopLobbyDealSide:
	var side: CoopLobbyDealSide = CoopLobbyDealSide.of({"scrap_alloy": mark, "circuit_shards": 1000000,
		"cell_salts": 1000000, "core_glass": 1000000})
	for miner: int in CoopLobbyDealSide.most_miners():
		side.miners.append({"role": "reactor_hand", "rank": 4,
			"story": ("%d " % miner).rpad(CoopLobbyDealSide.STORY_MAX_BYTES, "x")})
	return side


## Three players, 2 and 3 on a visit to 1.
func begin() -> void:
	lobby = CoopLobby.new()
	table = CoopLobbyDealTable.new()
	now = 0.0
	_on_way.clear()
	for id: int in [1, 2, 3]:
		lobby.join("Pilot %d" % id, CoopLobbyParty.ship())
		lobby.set_base(id, 1)
		desks[id] = CoopLobbyDealDesk.new()
		up[id] = []
		down[id] = []


## Players 1 and 2 have a list, 1 coil for 3.
func open_list() -> void:
	begin()
	desks[1].open_with(2)
	flow()
	desks[1].offer(CoopLobbyDealSide.of({"coil": 1}))
	desks[2].offer(CoopLobbyDealSide.of(COILS))
	flow()


## Everything goes through until nothing more is said.
func flow() -> void:
	for _turn: int in 12:
		now += 0.02
		for id: int in desks:
			send(id)
			hear_all(id)
		table_steps()
		for id: int in desks:
			deliver_all(id)


func send(id: int) -> void:
	up[id].append_array(desks[id].take_due(id, now))


func hear_all(id: int) -> void:
	while not up[id].is_empty():
		hear_one(id)


func hear_one(id: int) -> void:
	if not up[id].is_empty():
		table.hear(lobby, id, CoopLobbyMessages.decode(up[id].pop_front()))


func table_steps() -> void:
	table.step(lobby, now)
	for mail: Array in table.outbox:
		down[mail[0]].append(mail[1])
	table.outbox.clear()


func deliver_all(id: int) -> void:
	while not down[id].is_empty():
		deliver_one(id)


func deliver_one(id: int) -> void:
	if not down[id].is_empty():
		desks[id].hear(CoopLobbyMessages.decode(down[id].pop_front()))


## One frame of 1/72 s as the host and its joiners have it, in `CoopLobbyDealTable.run`'s
## order: player 1 is the host's own pilot, who waits for no network, and the others'
## messages take `one_way_s` seconds each way.
func frame(one_way_s: float) -> void:
	now += 1.0 / 72.0
	while not _on_way.is_empty() and _on_way[0][0] <= now:
		var arrived: Array = _on_way.pop_front()
		var message: Dictionary = CoopLobbyMessages.decode(arrived[3])
		if arrived[1]:
			table.hear(lobby, arrived[2], message)
		else:
			desks[arrived[2]].hear(message)
	send(1)
	hear_all(1)
	table_steps()
	deliver_all(1)
	for id: int in [2, 3]:
		for bytes: PackedByteArray in down[id]:
			_on_way.append([now + one_way_s, false, id, bytes])
		down[id].clear()
		for bytes: PackedByteArray in desks[id].take_due(id, now):
			_on_way.append([now + one_way_s, true, id, bytes])
