class_name CoopLobby
extends RefCounted

## The co-op lobby behind the station (#2296, MP-1, MP-11, CRF-4): up to
## `MAX_PLAYERS` players, each with a name, a ready mark and the fitted ship
## they bring (decision record 0016, choice 4), and the host's launch. No view
## and no sockets: the host's lobby changes through `join`, `leave`,
## `set_ready` and `launch`, and each client's lobby follows by `apply`ing the
## host's `state_message` and `launch_message`, so both hold the same players.
##
## Players stay in joining order; that order is the ship order at launch, so
## the host, who joins first, flies ship 0.

const MAX_PLAYERS: int = 4

var players: Array[CoopLobbyPlayer] = []
## Set by a host's `launch`, or a client's `apply` of the launch.
var launched: CoopLaunch = null
## Whether players' shots hit each other on the run to launch: the host's
## choice (#2744), off until they turn it on.
var friendly_fire: bool = false
## The level the host's kept team run flies next and how many it has, when the host
## chose to launch that run (#3211, RUN-8); 0 and 0 for a new run, as a lobby opens.
var kept_level: int = 0
var kept_levels: int = 0
## What each player's base shows (#3292), as far as it has come.
var cards: CoopLobbyCards = CoopLobbyCards.new()
## How the pilots stand in the base they are in (#3296).
var poses: CoopLobbyPoses = CoopLobbyPoses.new()
## The team's coming together before a launch (#3295).
var gather: CoopLobbyGather = CoopLobbyGather.new()
## What the pilots say to each other (#3297), and whom this one muted.
var voice: CoopLobbyVoice = CoopLobbyVoice.new()
## This pilot's end of the list they build with another at a terminal (#3335).
var deal_desk: CoopLobbyDealDesk = CoopLobbyDealDesk.new()
## On a client, the host's id for this player (0 until the host says).
var my_id: int = 0
## Why the most recent change was refused; empty after one that worked.
var refusal: String = ""

var _next_id: int = 1


## Host: adds a player; returns their id, or 0 with `refusal` set. The
## first player is the host's own (`CoopLobbyPlayer.LINK_HOST`).
func join(name: String, ship: String) -> int:
	var read: Replay = Replay.new(0, 1)
	refusal = _join_problem(name.strip_edges(), ship, read)
	if refusal != "":
		return 0
	var player: CoopLobbyPlayer = CoopLobbyPlayer.new(_next_id, name.strip_edges(), false, ship)
	player.guns = guns_of(read.ship_loadouts.get(0))
	player.link = CoopLobbyPlayer.LINK_HOST if players.is_empty() else CoopLobbyPlayer.LINK_GOOD
	_next_id += 1
	players.append(player)
	return player.id


## The primary weapon ids of `loadout`, each once, in slot order, joined by ",".
static func guns_of(loadout: ShipLoadout) -> String:
	var ids: PackedStringArray = PackedStringArray()
	if loadout != null:
		for id: String in loadout.primary_ids:
			if id != "" and not ids.has(id):
				ids.append(id)
	return ",".join(ids)


## Host: sets player `id`'s link; true when it changed.
func set_link(id: int, link: int) -> bool:
	var player: CoopLobbyPlayer = find(id)
	if player == null or player.link == link:
		return false
	player.link = link
	return true


## Host: removes player `id`; false if there is none or the run has started.
func leave(id: int) -> bool:
	var player: CoopLobbyPlayer = find(id)
	if player == null or launched != null:
		return false
	players.erase(player)
	cards.keep_only(players)
	poses.keep_only(self)
	voice.keep_only(self)
	for guest: CoopLobbyPlayer in players:
		if guest.base == id:
			guest.base = guest.id  # Their host has gone, so they are home.
	return true


## Host: player `id` is in the base of player `base` (#3296); false when that changes nothing.
func set_base(id: int, base: int) -> bool:
	var player: CoopLobbyPlayer = find(id)
	if player == null or player.base == base or find(base) == null or launched != null:
		return false
	player.base = base
	return true


## Host: player `id` has another ship and base card since a deal (#3336). False, and
## nothing changes, for a ship a joiner would be refused with or after the launch.
func renew(id: int, ship: String, card: PackedByteArray) -> bool:
	var player: CoopLobbyPlayer = find(id)
	var read: Replay = Replay.new(0, 1)
	if player == null or launched != null or _ship_problem(ship, read) != "":
		return false
	player.ship = ship
	player.guns = guns_of(read.ship_loadouts.get(0))
	cards.renew(id, card)
	return true


## Host: marks player `id` ready or not; false if there is none or the run has started.
func set_ready(id: int, ready: bool) -> bool:
	var player: CoopLobbyPlayer = find(id)
	if player == null or launched != null:
		return false
	player.ready = ready
	return true


## Host: turns friendly fire on or off; false when it changes nothing or the run has started.
func set_friendly_fire(on: bool) -> bool:
	if launched != null or friendly_fire == on:
		return false
	friendly_fire = on
	return true


## Host: has the launch fly the kept run on, its next level `level` of `levels`, or a
## new run with 0 and 0; false when it changes nothing or the run has started.
func set_kept_run(level: int, levels: int) -> bool:
	if launched != null or (kept_level == level and kept_levels == levels):
		return false
	kept_level = level
	kept_levels = levels
	return true


## Why the host cannot launch now, or "".
func launch_problem() -> String:
	if launched != null:
		return "the run has already started"
	if players.is_empty():
		return "no one has joined"
	var waiting: PackedStringArray = PackedStringArray()
	for player: CoopLobbyPlayer in players:
		if not player.ready:
			waiting.append(player.name)
	return "" if waiting.is_empty() else "waiting for %s to be ready" % ", ".join(waiting)


## Host: starts the run of `levels` levels once every player is ready; null with `refusal` set otherwise.
func launch(run_seed: int, level_seed: int, levels: int = 0) -> CoopLaunch:
	refusal = launch_problem()
	if refusal != "":
		return null
	var ships: Array[String] = []
	for player: CoopLobbyPlayer in players:
		ships.append(player.ship)
	launched = CoopLaunch.new(run_seed, level_seed, ships, levels, friendly_fire)
	return launched


## The launch led to no game because of `why` (#3331): everything is as before it, but
## nobody is ready, so that the next one waits for everyone.
func call_off(why: String) -> void:
	launched = null
	for player: CoopLobbyPlayer in players:
		player.ready = false
	gather.fail(why)


## Host: the players as a client with id `your_id` should see them.
func state_message(your_id: int = 0) -> PackedByteArray:
	return CoopLobbyMessages.encode_state(players, your_id, friendly_fire, kept_level, kept_levels)


## Host: the launch for every client; empty before `launch`.
func launch_message() -> PackedByteArray:
	return CoopRunMessages.encode_launch(launched) if launched != null else PackedByteArray()


## Client: follows a message from the host. Returns "" or the problem; a
## refusal is kept in `refusal`, not returned as a problem.
func apply(bytes: PackedByteArray) -> String:
	var message: Dictionary = CoopLobbyMessages.decode(bytes)
	if message.has("error"):
		return message["error"]
	match int(message["type"]):
		CoopLobbyMessages.STATE:
			players.assign(message["players"])
			my_id = message["your_id"]
			friendly_fire = message["friendly_fire"]
			kept_level = message["kept_level"]
			kept_levels = message["kept_levels"]
			cards.keep_only(players)
			poses.keep_only(self)
			voice.keep_only(self)
			refusal = ""
		CoopLobbyMessages.REFUSED:
			refusal = message["reason"]
		CoopLobbyMessages.LAUNCH:
			launched = message["launch"]
		CoopLobbyMessages.CARD:
			if find(message["id"]) != null:
				cards.renew(message["id"], message["card"])
		CoopLobbyMessages.GATHER:
			if message["home"]:
				call_off(message["reason"])
			else:
				gather.turn(message["on"], message["reason"])
		CoopLobbyMessages.DEAL:
			deal_desk.hear(message)
		_:
			return "a client takes no lobby message of type %d" % message["type"]
	return ""


func find(id: int) -> CoopLobbyPlayer:
	for player: CoopLobbyPlayer in players:
		if player.id == id:
			return player
	return null


## `name`, or the first of "name 2", "name 3", ... not in the lobby.
func free_name(name: String) -> String:
	var taken: Dictionary[String, bool] = {}
	for player: CoopLobbyPlayer in players:
		taken[player.name] = true
	if not taken.has(name):
		return name
	var number: int = 2
	while taken.has("%s %d" % [name, number]):
		number += 1
	return "%s %d" % [name, number]


## One line per player, "name: ready" or "name: not ready", for tests and logs.
func describe() -> String:
	var lines: PackedStringArray = PackedStringArray()
	for player: CoopLobbyPlayer in players:
		lines.append("%d %s: %s" % [player.id, player.name, "ready" if player.ready else "not ready"])
	return "\n".join(lines)


## `describe` with what the slot tiles add, each player's link and guns
## (#2702), whose base they are in (#3296), the friendly fire choice (#2744) and
## the run to launch (#3211), so a poll sees a change the screen must draw.
func shown() -> String:
	var lines: PackedStringArray = PackedStringArray([describe(), "friendly fire: %s" % friendly_fire,
		"kept run: %d of %d" % [kept_level, kept_levels]])
	for player: CoopLobbyPlayer in players:
		lines.append("%d %d %d %s" % [player.id, player.link, player.base, player.guns])
	return "\n".join(lines)


func _join_problem(name: String, ship: String, read: Replay) -> String:
	if launched != null:
		return "the run has already started"
	if gather.on:
		return "the team is leaving"  # Not ready, a newcomer would stop the launch.
	if players.size() >= MAX_PLAYERS:
		return "the lobby is full: %d players at most" % MAX_PLAYERS
	if name.is_empty():
		return "a player needs a name"
	if name.to_utf8_buffer().size() > CoopLobbyMessages.MAX_NAME_BYTES:
		return "the name is longer than %d bytes" % CoopLobbyMessages.MAX_NAME_BYTES
	for player: CoopLobbyPlayer in players:
		if player.name == name:
			return "%s is already in the lobby" % name
	return _ship_problem(ship, read)


## Why `ship` cannot fly from this lobby, or ""; `read` gets what it carries.
func _ship_problem(ship: String, read: Replay) -> String:
	if ship.to_utf8_buffer().size() > CoopLobbyMessages.MAX_SHIP_BYTES:
		return "the fitted ship is too large to send"
	var reason: String = ReplayShipLines.read_ship(read, 0, ship, SpawnLoader.module_ids(ShipLoadout.MODULE_DIRS),
		SpawnLoader.hold_slots_cap(), SpawnLoader.meltdown_seconds_cap())
	return "" if reason == "" else "the fitted ship was refused: %s" % reason
