class_name VoiceWhoTalks
extends RefCounted

## Shows who is talking in a co-op game (#3272, MP-9, MP-10): their names near the edge
## of the view (`VoiceTalkersSign`) and a loudspeaker over their ship (`PilotMark`).
## `VoiceWiring` owns it, tells it the frames it plays and calls `show` once a frame.
## At the base it shows the names alone. It reads places only and writes no simulation state (MP-2).

var talkers: VoiceTalkers = null
## Null without a camera.
var sign: VoiceTalkersSign = null
## The ships shown as talking this frame, and those of them too far away to be heard.
var ships: Array[int] = []
var far: Array[int] = []


## Hangs the names under `camera`.
func attach(camera: Node3D) -> void:
	var look: VoiceTalkersLook = VoiceTalkersLook.new()
	talkers = VoiceTalkers.new(look)
	sign = VoiceTalkersSign.hang_under(camera, look)


func hear(ship: int, loudest: float, now: float) -> void:
	if talkers != null:
		talkers.hear(ship, loudest, now)


## Shows who talks at `now`. `places`: ship -> where its voice sits; `ears`: where this
## pilot listens, in the same space, and where a pilot who is out has their voice (#3240), so
## they are never too far; `order`: the ships as `ships_view` draws them.
func show(now: float, places: Dictionary[int, Vector3], ears: Vector3, order: Array[int],
		ships_view: OtherShipsView) -> void:
	if talkers == null:
		return
	ships = talkers.talking(now)
	far = ships.filter(func(ship: int) -> bool:
		return places.has(ship) and places[ship].distance_to(ears) > VoiceSpeakers.MAX_DISTANCE)
	if sign != null:
		sign.show_talking(ships, far)
	_mark(order, ships_view)


## The names of who talks in `lobby` at the base (#3299), where every voice is heard. A
## pilot's number is their place in the lobby, as on the Co-op board: their ship at launch.
func show_team(now: float, lobby: CoopLobby) -> void:
	if talkers == null:
		return
	ships = []
	far = []
	for id: int in talkers.talking(now):
		var place: int = lobby.players.find(lobby.find(id))
		if place >= 0:
			ships.append(place)
	if sign != null:
		sign.show_talking(ships, far)


## The pilot of `ship` was muted.
func forget(ship: int) -> void:
	if talkers != null:
		talkers.forget(ship)


## The game ended, or another begins: the marks stay on the models, which the next game
## gives to other pilots.
func clear(order: Array[int], ships_view: OtherShipsView) -> void:
	if talkers == null:
		return
	talkers.clear()
	ships = []
	far = []
	if sign != null:
		sign.show_talking(ships, far)
	_mark(order, ships_view)


func _mark(order: Array[int], ships_view: OtherShipsView) -> void:
	if ships_view == null:
		return
	for index: int in mini(order.size(), ships_view.models().size()):
		var how: String = ""
		if ships.has(order[index]):
			how = PilotMark.TOO_FAR if far.has(order[index]) else PilotMark.HEARD
		ships_view.crew_of(index).show_talking(how)
