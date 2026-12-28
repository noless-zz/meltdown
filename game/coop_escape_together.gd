class_name CoopEscapeTogether
extends RefCounted

## Carries the presses on a co-op level's escape screen between the headsets (#3152,
## decision record 0024, MP-1, MP-2, RUN-3), so that the team leaves it together.
## `EscapeEndWiring` takes the pilot's press and asks `CoopEscapeReady.goes_on`; the
## host counts here and tells each joiner how the team stands whenever that changes.
## It is the same before a shaft choice and before the way home.
##
## A joiner who comes back once the team has gone on presses for themselves. So does
## one whose host has gone silent: they are not kept from going on as they always
## could, and `CoopHostWatch` brings them home if the host stays away.
##
## Static, beside `CoopNextLevel`; it writes no simulation state.


## Once per frame for the flight flown now, before its escape screen; `now_msec` is the scene's clock.
static func follow(flight: CoopFlight, now_msec: int) -> void:
	if flight.coop == null or flight.end_reason != "":
		return
	if flight.is_host():
		if flight.coop.host != null:
			_count(flight, flight.coop.host)
	elif flight.coop.client != null:
		_hear(flight, flight.coop.client, now_msec)


## Whether the team has gone on and this pilot's screen, on this very frame, has not:
## a last level's host leaves right after its word, which is then no lost host.
static func leaving(flight: CoopFlight) -> bool:
	var ready: CoopEscapeReady = flight.escape_ready
	var agreed: Sim = flight.agreed_sim()
	return ready.stand == CoopEscapeReady.Stand.GO and not ready.went_on and agreed != null \
		and agreed.outcome() == ExitRule.Outcome.ESCAPED


static func _count(flight: CoopFlight, host: NetHost) -> void:
	var ready: CoopEscapeReady = flight.escape_ready
	for ship: int in host.escape_presses:
		if host.escape_presses[ship] == flight.level_index:
			ready.press(ship)
	host.escape_presses.clear()
	if ready.pressed:
		ready.press(0)
	ready.count(host.present_ships(), host.time_msec)
	for ship: int in ready.told.keys():
		if not ready.pilots.has(ship):
			ready.told.erase(ship)  # Back later, they are told anew.
	if ready.ready.is_empty() and not ready.over and ready.told.is_empty():
		return  # Nobody has pressed yet.
	for ship: int in ready.pilots:
		var word: PackedByteArray = NetEscapeMessages.encode_team(flight.level_index, ready.stand_of(ship),
			maxi(ready.seconds_left, 0), ready.pilots, ready.ready)
		if ship != 0 and ready.told.get(ship) != word and host.send_to_ship(ship, word):
			ready.told[ship] = word


static func _hear(flight: CoopFlight, client: NetClient, now_msec: int) -> void:
	var ready: CoopEscapeReady = flight.escape_ready
	if ready.pressed and ready.pressed_msec < 0 and client.send_escape_press(flight.level_index):
		ready.pressed_msec = now_msec
	var word: Dictionary = client.escape_team
	if not word.is_empty() and int(word["level_index"]) == flight.level_index:
		ready.hear(word)
	if ready.stand != CoopEscapeReady.Stand.TOGETHER:
		return
	var silent: bool = ready.pressed_msec >= 0 and flight.watch != null and flight.watch.silent() \
		and now_msec - ready.pressed_msec >= ready.wait.wait_msec
	if silent or not client.next_level.is_empty():
		ready.stand = CoopEscapeReady.Stand.ALONE
