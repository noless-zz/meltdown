class_name LocalSessionHosted
extends LocalSessionFrames

## The part of `LocalSession` that flies the player's ship in a co-op game (#2311,
## PRF-9): what a tick of `HostedCoop` gives the view, and where the view is between
## two of them. Split out of `LocalSession` to keep it small (#3095).
## `LocalSession` extends this class, so every name stays on the session.

var sim: Sim
## The co-op game this headset hosts (`fly_hosted`, #2311); null otherwise.
var hosted: HostedCoop = null
## Ticks run by the most recent `advance` call; in co-op a tick the agreed game was
## too late for counts, one not due yet (`HostedCoop.rested`) does not.
var ticks_last_advance: int = 0

## The latest co-op tick could not be flown, so the view holds the last pose.
var _stalled: bool = false
## Events of every tick run by the latest `advance`, in tick order.
var _frame_events: Array[SimEvent] = []


## Flies the player's ship in `coop`, a co-op game this headset already
## hosts (#2311, PRF-9): each local tick runs the host, the player's predicting
## client and any bots, and the view draws the player's predicted sim. The
## session records no replay; the host's own sim is the record (ARC-2).
func fly_hosted(coop: HostedCoop) -> void:
	hosted = coop
	sim = coop.sim()
	rolls_back = true  # The prediction's replays make new projectile objects every tick.
	own_ship = maxi(coop.client.own_ship, 0)
	own_shift = OwnShipShift.new(coop.client.prediction)
	late_events = LateEvents.follow(coop.client)
	_take_start_snapshots(sim)


## A copy of the `SimEvent`s of every tick run by the latest `advance`, in order; empty when it
## ran none. `Sim.last_events` holds only the last tick, so a frame that runs two would lose the
## first one's wall impact. In co-op the own ship's late ones come too (`LateEvents`, #2961).
func frame_events() -> Array[SimEvent]:
	return _frame_events.duplicate()


## A tick the agreed sim is too far behind to fly is still spent, so a stall
## shows as a held pose rather than a burst of catch-up ticks later.
func _run_hosted_tick() -> void:
	var flown: bool = hosted.tick()
	if flown or not hosted.rested:
		_take_hosted_tick(flown)


func _take_hosted_tick(flown: bool) -> void:
	_stalled = not flown
	ticks_last_advance += 1
	if flown:
		own_ship = maxi(hosted.client.own_ship, 0)
		var expected: Array[SimEvent] = hosted.client.prediction.own_events_after(sim.tick - late_events.window_ticks - 1)
		_frame_events.append_array(late_events.shown_with(sim.last_events, own_ship, sim.tick, expected))
		_take_tick_snapshots(sim)


## Where the view is between the last two ticks flown, `part` of the way to the next
## 60 Hz tick. While the game brings its lead down (`LeadKeeper`, #3095) its ticks
## are longer than that, so one can fall due in between; it is flown now, and
## the ship is seen to fly slower and never to stop and go.
func _hosted_fraction(part: float) -> float:
	if hosted.lead.due_early(part):
		_take_hosted_tick(hosted.fly_tick())
	# Blending the last two ticks again would show a ship that waits shaking.
	return 1.0 if _stalled else clampf(hosted.lead.flight + part * hosted.lead.pace, 0.0, 1.0)
