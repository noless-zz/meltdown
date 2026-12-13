class_name CoopLobbyPlayer
extends RefCounted

## One player in a co-op lobby (#2296). `id` is given by the host on joining
## and never reused in that lobby, so a ready mark sent just as someone else
## leaves still reaches the right player. Only the host holds `ship`.

var id: int = 0
var name: String = ""
var ready: bool = false
## The player's fitted ship as `ReplayShipLines.ship_text`; empty on clients.
var ship: String = ""


func _init(p_id: int = 0, p_name: String = "", p_ready: bool = false, p_ship: String = "") -> void:
	id = p_id
	name = p_name
	ready = p_ready
	ship = p_ship
