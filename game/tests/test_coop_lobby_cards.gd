extends RefCounted

## The co-op lobby hands everyone's base card round (#3292, COOP-7, MP-1, MP-4,
## MP-5, MP-7), over 127.0.0.1: on one network and by room code, to who comes
## late, and without a card ever costing a player their place or their launch.

const BaseCardTests := preload("res://tests/test_base_card.gd")


func test_two_players_have_each_others_card() -> String:
	var party: CoopLobbyParty = CoopLobbyParty.new()
	var problem: String = party.open(CoopLobbyParty.plain(1))
	var guest: CoopLobbyGuest = party.join(PackedByteArray())
	if problem == "" and not party.until(func() -> bool: return guest.lobby.cards.state(1) == CoopLobbyCards.THERE):
		problem = "the host's card never came: %s" % party.describe()
	if problem == "" and party.host.lobby.cards.state(2) != CoopLobbyCards.WAITING:
		problem = "a card nobody sent is there"
	guest.offer_card(CoopLobbyParty.plain(2))  # As late as it likes.
	if problem == "" and not party.until(party.all_cards.bind(2)):
		problem = "the joiner's card never came: %s" % party.describe()
	for lobby: CoopLobby in party.lobbies():
		for id: int in [1, 2]:
			if problem == "" and lobby.cards.bytes_of(id) != CoopLobbyParty.plain(id):
				problem = "player %d holds other bytes for player %d" % [lobby.my_id, id]
		if problem == "" and lobby.cards.state(3) != CoopLobbyCards.WAITING:
			problem = "a player who is not there has a card"
	party.stop()
	return problem


## Two on the network, one by room code who comes last, 1000 miners each.
func test_four_players_one_by_code_and_late_and_one_leaving() -> String:
	var cards: Array[PackedByteArray] = []
	for player: int in 4:
		cards.append(BaseCardBytes.write(BaseCardTests._card(1000 + player)))
	var party: CoopLobbyParty = CoopLobbyParty.new()
	var problem: String = party.open(cards[0])
	if problem == "":
		problem = party.open_room()
	if problem == "":
		party.join(cards[1])
		if not party.until(party.all_cards.bind(2)):
			problem = "two players: %s" % party.describe()
	if problem == "":
		party.join(cards[2])
		if not party.until(party.all_cards.bind(3)):
			problem = "three players: %s" % party.describe()
	if problem == "":
		party.join(cards[3], true)
		if not party.until(party.all_cards.bind(4)):
			problem = "four players: %s" % party.describe()
	for lobby: CoopLobby in party.lobbies():
		for player: int in 4:
			if problem == "" and lobby.cards.bytes_of(player + 1) != cards[player]:
				problem = "player %d holds other bytes for player %d" % [lobby.my_id, player + 1]
	if problem == "":
		party.guests[0].stop()
		party.guests.remove_at(0)
		if not party.until(func() -> bool: return party.lobbies().all(
				func(lobby: CoopLobby) -> bool: return lobby.players.size() == 3)):
			problem = "the player who left is still there"
		for lobby: CoopLobby in party.lobbies():
			if problem == "" and (lobby.cards.state(2) != CoopLobbyCards.WAITING or not lobby.cards.bytes_of(2).is_empty()):
				problem = "player %d kept the card of the one who left" % lobby.my_id
		if problem == "" and not party.all_cards(3):
			problem = "someone else's card went too: %s" % party.describe()
	party.stop()
	return problem


## The largest cards a lobby takes, three joiners by code and the ready marks,
## all within the credit a connection has at one moment: the server's clock stands still.
func test_a_full_lobby_by_code_stays_inside_the_relays_budget() -> String:
	for card: PackedByteArray in [BaseCardBytes.write(BaseCardTests._card(1000)), CoopLobbyParty.plain(7, CoopLobbyCards.MAX_BYTES)]:
		var party: CoopLobbyParty = CoopLobbyParty.new()
		var problem: String = party.open(card)
		if problem == "":
			problem = party.open_room()
		if problem == "":
			for joiner: int in 3:
				party.join(card, true)
			if not party.until(party.all_cards.bind(4)):
				problem = party.describe()
		if problem == "":
			problem = _launches(party)
		if problem == "" and party.service.budget.dropped > 0:
			problem = "the server dropped %d packets" % party.service.budget.dropped
		party.stop()
		if problem != "":
			return "cards of %d bytes: %s" % [card.size(), problem]
	return ""


func test_a_refused_card_costs_nobody_their_place() -> String:
	var bad: PackedByteArray = CoopLobbyParty.plain(66)
	var check: Callable = func(card: PackedByteArray) -> String: return "it is bad" if card == bad else ""
	var large: PackedByteArray = CoopLobbyParty.plain(3, CoopLobbyCards.MAX_BYTES + 1)
	var party: CoopLobbyParty = CoopLobbyParty.new()
	var problem: String = party.open(CoopLobbyParty.plain(1), check)
	party.join(bad, false, check)
	party.join(large, false, check)
	var none: CoopLobbyGuest = party.join(PackedByteArray())
	none.offer_card(PackedByteArray(), check)
	if problem == "" and not party.until(party.all_cards.bind(4)):
		problem = "the cards never came: %s" % party.describe()
	for lobby: CoopLobby in party.lobbies():
		if problem == "" and lobby.cards.state(1) != CoopLobbyCards.THERE:
			problem = "player %d refused the good card" % lobby.my_id
		for player: CoopLobbyPlayer in lobby.players:
			if problem == "" and player.id > 1 and (lobby.cards.state(player.id) != CoopLobbyCards.REFUSED
					or lobby.cards.refusal(player.id) == ""):
				problem = "player %d took card %d" % [lobby.my_id, player.id]
	if problem == "":
		problem = _launches(party)
	party.stop()
	return problem


## Only a player's first card counts, and only as their own.
func test_a_joiner_cannot_send_more_cards_or_anothers() -> String:
	var party: CoopLobbyParty = CoopLobbyParty.new()
	var problem: String = party.open()
	var guest: CoopLobbyGuest = party.join(PackedByteArray())
	var other: CoopLobbyGuest = party.join(PackedByteArray())
	if problem == "" and not party.until(func() -> bool: return guest.is_in() and other.lobby.players.size() == 3):
		problem = "the joiners were not let in"
	if problem == "":
		var mine: int = guest.lobby.my_id
		for mark: int in [5, 6]:
			guest._host.send(0, CoopLobbyMessages.encode_card(1, CoopLobbyParty.plain(mark)), ENetPacketPeer.FLAG_RELIABLE)
		party.until(func() -> bool: return other.lobby.cards.state(mine) == CoopLobbyCards.THERE)
		guest.set_ready(true)  # Sent after both, so both have been read once it shows.
		party.until(func() -> bool: return other.lobby.find(mine).ready)
		for lobby: CoopLobby in [party.host.lobby, other.lobby]:
			if lobby.cards.bytes_of(mine) != CoopLobbyParty.plain(5) or lobby.cards.state(1) != CoopLobbyCards.WAITING:
				problem = "player %d holds %s" % [lobby.my_id, lobby.cards.bytes_of(mine)]
	party.stop()
	return problem


func test_a_card_is_due_once_and_never_to_its_own_pilot() -> String:
	var cards: CoopLobbyCards = CoopLobbyCards.new()
	for id: int in [1, 2]:
		cards.put(id, CoopLobbyParty.plain(id))
	if cards.take_due(2) != [1] or not cards.take_due(2).is_empty():
		return "player 2 is not sent just player 1's card, once"
	cards.put(3, CoopLobbyParty.plain(3))
	return "" if cards.take_due(2) == [3] and cards.take_due(3) == [1, 2] else "a later card or joiner is missed"


## The host launches in the very poll that would send the cards on.
func test_a_launch_does_not_wait_for_the_cards() -> String:
	var party: CoopLobbyParty = CoopLobbyParty.new()
	var problem: String = party.open()
	for joiner: int in 2:
		party.join(PackedByteArray())
	if problem == "" and not party.until(func() -> bool: return party.lobbies().all(
			func(lobby: CoopLobby) -> bool: return lobby.players.size() == 3)):
		problem = "the joiners were not let in"
	party.host.set_friendly_fire(true)
	if problem == "" and not _ready(party):
		problem = "the team was never ready"
	party.host.offer_card(CoopLobbyParty.plain(1, CoopLobbyCards.MAX_BYTES))
	party.guests[0].offer_card(CoopLobbyParty.plain(2, CoopLobbyCards.MAX_BYTES))
	if problem == "" and party.host.launch(41, 42) == null:
		problem = "the host could not launch: %s" % party.host.lobby.refusal
	if problem == "" and not party.until(func() -> bool: return party.guests.all(
			func(guest: CoopLobbyGuest) -> bool: return guest.lobby.launched != null)):
		problem = "the launch never came"
	for guest: CoopLobbyGuest in party.guests:
		if problem == "" and (guest.problem != "" or guest.lobby.launched.run_seed != 41
				or not guest.lobby.launched.friendly_fire or guest.lobby.launched.ships.size() != 3):
			problem = "a joiner got another launch, or '%s'" % guest.problem
		if problem == "" and guest.lobby.cards.state(1) != CoopLobbyCards.WAITING:
			problem = "the host sent a card after the launch"
	party.stop()
	return problem


static func _ready(party: CoopLobbyParty) -> bool:
	party.host.set_ready(true)
	for guest: CoopLobbyGuest in party.guests:
		guest.set_ready(true)
	return party.until(func() -> bool: return party.host.lobby.launch_problem() == "")


## "" when the team can ready up and every joiner gets the launch.
static func _launches(party: CoopLobbyParty) -> String:
	if not _ready(party):
		return "the team was never ready: %s" % party.describe()
	if party.host.launch(41, 42) == null:
		return "the host could not launch: %s" % party.host.lobby.refusal
	if not party.until(func() -> bool: return party.guests.all(
			func(guest: CoopLobbyGuest) -> bool: return guest.lobby.launched != null)):
		return "the launch never came: %s" % party.describe()
	return ""
