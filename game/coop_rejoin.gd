class_name CoopRejoin
extends RefCounted

## A dropped joiner's way back into a running co-op game (#2393, MP-8). When a
## joiner's level ends early after the game was under way (its connection or
## the host went quiet), the host keeps its ship for `NetSlots.REJOIN_TICKS`,
## five minutes. This holds what taking it back needs: the launch, the host's
## address, the ship and the token from the welcome. The Co-op station offers
## Rejoin while `seconds_left` is above zero; the flight it makes joins the
## same game with `NetClient.rejoin_as`, and the host sends the agreed state.
##
## Only a game joined on this network is offered: a room-code game's relay
## seat closed with the drop and the relay has no seat for a late joiner.
## It writes no simulation state (MP-2); it sits beside `main.gd` with
## `CoopFlight`, which it makes.

## The host keeps the ship this long; the offer is gone after it.
const WINDOW_SECONDS: float = float(NetSlots.REJOIN_TICKS) / NetMeter.TICKS_PER_SECOND

var launch: CoopLaunch = null
var address: String = ""
var ship: int = -1
var token: int = 0
var muted: Array[int] = []
## The co-op run the dropped player flew and its level, so a drop past level 1
## comes back into the run where it was; null for a launch of one level.
var run: CoopRun = null
var level_index: int = 0
## What that level is flown with (#2933): the run may have moved past it.
var terms: CoopLevelTerms = null
## The station's clock when the offer was made.
var since_seconds: float = 0.0


## The offer after `flight` ended early, at the station's clock `now_seconds`;
## null when there is nothing to rejoin: the host's own flight, a level that
## ended for another reason or never started, or a room-code game.
static func after(flight: CoopFlight, now_seconds: float) -> CoopRejoin:
	if flight == null or flight.is_host() or flight.end_reason == "" or flight.relay != null:
		return null
	var hosted: HostedCoop = flight.coop
	if hosted == null or hosted.client == null or hosted.relay != null or hosted.waiting():
		return null
	var client: NetClient = hosted.client
	if client.own_ship < 0 or client.rejoin_token < 0:
		return null
	var offer: CoopRejoin = CoopRejoin.new()
	offer.launch = flight.launched
	offer.address = flight.address
	offer.ship = client.own_ship
	offer.token = client.rejoin_token
	offer.muted = flight.muted_ships.duplicate()
	offer.run = flight.coop_run
	offer.level_index = flight.level_index
	offer.terms = flight.level_terms()
	offer.since_seconds = now_seconds
	return offer


## Seconds until the host lets the ship go, at the station's clock; 0 once past.
func seconds_left(now_seconds: float) -> float:
	return maxf(0.0, WINDOW_SECONDS - (now_seconds - since_seconds))


## A joiner's flight back into the game, on the same ship.
func flight() -> CoopFlight:
	var back: CoopFlight = CoopFlight.joining(launch, address, muted)
	back.rejoin = self
	back.coop_run = run
	back.level_index = level_index
	back.terms = terms
	return back
