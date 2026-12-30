class_name HubGather
extends RefCounted

## Brings the team to the host's base before a co-op launch (#3295; COOP-7, MP-1,
## CRW-2, CMF-8, MP-8). The host's Launch asks everyone in the lobby at once
## (`CoopLobbyGather`); the hatch takes each pilot there under its own fade
## (`HubDock.follow`), the host home if he is away. The launch goes on, as it does
## without a team elsewhere, once all are there or `HubDock.gather_seconds` are over:
## who has not come by then, as with no base card, leaves from where they are.
##
## A launch that cannot go on, as when somebody took their ready mark back, sends
## everyone home with the reason. The lobby stays open.
##
## It writes the lobby and nothing of the simulation (MP-2). It sits beside `main.gd`
## with `HubDock`, for the same reason.

## Host: how long the launch has waited for the team, the last one's once it began.
var waited: float = 0.0

var _lobby: CoopLobby = null
## Whether that lobby's team was coming together on the frame before.
var _was_on: bool = false


## One frame of `seconds` at the open base of `hub`, after its station heard the network.
func step(hub: HubWiringBase, seconds: float) -> void:
	var lobby: CoopLobby = hub.coop.lobby
	if lobby != _lobby:
		_lobby = lobby
		_was_on = false
	if lobby == null:
		return
	if lobby.gather.on and hub.coop.lobby_host != null:
		waited = waited + seconds if _was_on else 0.0
		if (hub.dock.with_team(hub) and lobby.gather.all_here(lobby)) or waited >= hub.dock.gather_seconds:
			var problem: String = CoopStationLobby.leave(hub.coop)
			if problem == "":
				return
			hub.coop.lobby_host.gather(false, problem)
			_was_on = true  # Also when it failed on the frame it was asked for.
	if _was_on and not lobby.gather.on:
		_call_off(hub, lobby.gather.refusal)
	_was_on = lobby.gather.on


func _call_off(hub: HubWiringBase, reason: String) -> void:
	hub.dock.call_off(reason)
	if hub.stations != null and hub.stations.in_use != "":
		hub.stations.say_reason(reason)  # The room's sign is away while a station is in use.
	hub.coop.changed = true
