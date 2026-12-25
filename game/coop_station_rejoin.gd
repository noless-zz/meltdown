class_name CoopStationRejoin
extends RefCounted

## The Co-op station's Rejoin (#2393, #2963, MP-8), split out of `CoopStation`
## to keep it under 300 lines. A press asks the run's door where the team is
## now (`CoopRejoinWay`) and leaves the flight back once it answers; an offer
## that knows no door flies back at once, as before. The offer goes when it can
## no longer work, and the station shows why in a few words (`rejoin_gone`):
## the five minutes are up, the team's game or room has closed, the team let
## the ship go, or the player's run no longer matches the team's.

const TIME_UP: String = "the five minutes to come back are up"


## The pilot pressed Rejoin at the station's clock `now`.
static func press(station: CoopStation, now: float) -> void:
	var offer: CoopRejoin = station.rejoin
	if offer == null or station.rejoining != null or offer.seconds_left(now) <= 0.0:
		return
	if not CoopRejoinWay.asks(offer):
		station.flight = offer.flight()
		station.rejoin = null
		return
	station.rejoining = CoopRejoinWay.new(offer)
	station.rejoining.start()
	CoopStationRejoin.poll(station, now, 0.0)


## Once a frame, `seconds` after the last, at the station's clock `now`: counts
## the offer down and follows a Rejoin under way.
static func poll(station: CoopStation, now: float, seconds: float) -> void:
	var way: CoopRejoinWay = station.rejoining
	if way != null and way.poll(now):
		station.rejoining = null
		station.rejoin = null
		station.flight = way.flight
		if way.flight == null:
			CoopStationRejoin._gone(station, way.problem)
		station.changed = true
		return
	var offer: CoopRejoin = station.rejoin
	if offer == null or way != null:
		return
	if ceili(offer.seconds_left(now)) != ceili(offer.seconds_left(now - seconds)):
		station.changed = true  # The time left on the Rejoin row went down a second.
	if offer.seconds_left(now) <= 0.0:
		station.rejoin = null  # The host has let the ship go.
		CoopStationRejoin._gone(station, TIME_UP)


## The base is closing: a Rejoin under way is dropped.
static func stop(station: CoopStation) -> void:
	if station.rejoining != null:
		station.rejoining.stop()
	station.rejoining = null


static func _gone(station: CoopStation, reason: String) -> void:
	station.rejoin_gone = reason
	station.changed = true
