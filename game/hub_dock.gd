class_name HubDock
extends RefCounted

## The dock hatch in the home base (#3294; COOP-7, MP-1, MP-4, CRW-2, CMF-3,
## CMF-8): the way to a teammate's base and back. It is a station of the room whose
## rows come from here (`HubOutside`), so it is chosen, walked up to and pressed as
## the Co-op board beside it is, on every comfort preset.
##
## Its rows offer the base of each teammate in the lobby whose card has come
## (`CoopStationCards`), and home first while the pilot is away. A press asks;
## `follow` goes there on the next frame through `HubWiringBase.show_base`, whose
## fade is all there is of the way. It also brings the pilot home when the lobby or
## the pilot he visits is gone, and a sign in the room (`HubBaseSign`) says why, as
## it says whose base he stands in while away.
##
## While the host brings the team together for a launch (`HubGather`, #3295) it goes to
## his base by itself, and offers no other way.
##
## The words, times and the sign's place are data (`DEFAULT_FILE`, ARC-4); where
## the hatch stands is the room's file and `HubPlaces`'. It reads the lobby and
## writes no profile, fitting or simulation state (MP-2). It sits beside `main.gd`
## because it reads the net layer's lobby for the view, which may not.

const STATION: String = "dock"
const DEFAULT_FILE: String = "res://data/hub/dock.json"
const WORDS: Array[String] = ["title", "sign_closed", "sign_open", "sign_away", "no_lobby", "nobody_else", "home", "visit",
	"on_its_way", "cannot", "base_of", "teammate_left", "lobby_closed", "you_left", "no_launch"]
## Row actions; a teammate's lobby id comes after VISIT.
const HOME: String = "home"
## No launch waits longer than this for a pilot (#3295).
const GATHER_MAX: float = 2.0
const VISIT: String = "visit:"

## The base's Co-op station, whose lobby this is about; set as the base opens.
var coop: CoopStation = null
## Whose base the pilot is in, or on the way to: their lobby id, 0 for his own.
var host_id: int = 0
var host_name: String = ""
## Says whose base this is, or why he is home again; null before `hang`.
var sign: HubBaseSign = null
var words: Dictionary = {}
var notice_seconds: float = 0.0
## The longest a launch waits for the team to come to the host's base (#3295).
var gather_seconds: float = 0.0
## Why the file was rejected, naming the field; "" when it was read.
var error: String = ""

## The lobby `host_id` is of: another one has the same ids for other pilots.
var _lobby: CoopLobby = null
var _asked: String = ""
var _notice: String = ""
var _notice_left: float = 0.0
## Why the launch he was brought together for is off, until he is on his way home.
var _called_off: String = ""
## The rows and sign last told to be drawn.
var _drawn: String = ""
var _sign_look: Dictionary = {}


func _init(text: String = FileAccess.get_file_as_string(DEFAULT_FILE)) -> void:
	error = _read(text)
	if error != "":
		print("[meltdown] the dock's words were not read: %s" % error)


func _read(text: String) -> String:
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY or typeof((data as Dictionary).get("words")) != TYPE_DICTIONARY:
		return "the file must be an object with \"words\""
	for key: String in WORDS:
		if str(data["words"].get(key, "")) == "":
			return "words.%s is missing" % key
	var seconds: Variant = data.get("notice_seconds")
	if not typeof(seconds) in [TYPE_FLOAT, TYPE_INT] or float(seconds) <= 0.0:
		return "\"notice_seconds\" must be a number over 0"
	var gather: Variant = data.get("gather_seconds")
	if not typeof(gather) in [TYPE_FLOAT, TYPE_INT] or float(gather) < 0.0 or float(gather) > GATHER_MAX:
		return "\"gather_seconds\" must be a number from 0 to %s" % GATHER_MAX
	var fault: String = HubBaseSign.problem(data.get("base_sign"))
	if fault != "":
		return fault
	words = data["words"]
	notice_seconds = float(seconds)
	gather_seconds = float(gather)
	_sign_look = data["base_sign"]
	return ""


## Hangs the sign in `room`, once.
func hang(room: HubRoom) -> void:
	if error == "" and sign == null:
		sign = HubBaseSign.new(_sign_look)
		room.add_child(sign)


func title() -> String:
	return _word("title")


func screen() -> String:
	return STATION


func rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if host_id != 0:
		out.append(_row("home", HOME))
	var lobby: CoopLobby = coop.lobby if coop != null else null
	if lobby != null:
		for player: CoopLobbyPlayer in lobby.players:
			if player.id == lobby.my_id or player.id == host_id:
				continue
			match lobby.cards.state(player.id):
				CoopLobbyCards.THERE:
					out.append(_row("visit", VISIT + str(player.id), player.name))
				CoopLobbyCards.REFUSED:
					out.append(_row("cannot", "", player.name))
				_:
					out.append(_row("on_its_way", "", player.name))
	if out.is_empty():
		out.append(_row("no_lobby" if lobby == null else "nobody_else", ""))
	return out


## What the sign over the hatch says (`HubStationSigns`).
func sign_words() -> String:
	if host_id != 0:
		return _word("sign_away")
	return _word("sign_open" if rows().any(func(row: Dictionary) -> bool: return row["enabled"]) else "sign_closed")


## Asks for the way of a row's `action`; `follow` takes it.
func press(action: String) -> String:
	_asked = action
	return ""


## One frame of `seconds` at the open base of `hub`: goes where was asked, or
## home when there is no one to visit any more. True when the hatch or its sign
## has something else to show.
func follow(hub: HubWiringBase, seconds: float) -> bool:
	if not hub.visit.changing():  # During a launch `show_base` refuses.
		var reason: String = _why_home()
		if reason == "" and _called_off != "":
			reason = _word("no_launch").format({"reason": _called_off})
		if reason != "":
			if host_id == 0 or _go(hub, 0) == "":
				_called_off = ""
				_notice = reason
				_notice_left = notice_seconds
		elif coop != null and coop.lobby != null and coop.lobby.gather.on:
			if host_id != _team_base():
				_go(hub, _team_base())  # Asked again on the next frame when it cannot be yet.
		elif _asked != "":
			var refused: String = _go(hub, 0 if _asked == HOME else int(_asked.trim_prefix(VISIT)))
			if refused != "":
				print("[meltdown] the dock stays shut: %s" % refused)
		_notice_left -= seconds
	_asked = ""
	if coop != null and coop.lobby != null:
		coop.lobby.gather.with_host = with_team(hub)
	_say(hub)
	var shown: String = sign_words()
	for row: Dictionary in rows():
		shown += "\n%s%s" % [row["text"], row["action"]]
	var differs: bool = shown != _drawn
	_drawn = shown
	return differs


## Whether the pilot is where a launch would leave from, his view clear: in the host's
## base, or where he is when that base can never be shown.
func with_team(hub: HubWiringBase) -> bool:
	if hub.stations == null:
		return true
	return not hub.visit.changing() and (host_id == _team_base()
		or coop.lobby.cards.state(_team_base()) == CoopLobbyCards.REFUSED)


## The launch is off because of `reason`: the pilot goes home and reads why.
func call_off(reason: String) -> void:
	_called_off = reason


## The base closes: the pilot opens it at home again.
func close() -> void:
	host_id = 0
	host_name = ""
	_lobby = null
	_asked = ""
	_called_off = ""
	_notice = ""
	_drawn = ""
	if sign != null:
		sign.say("")


## Whose base the team launches from, as `host_id` has it: the host's, 0 on his own headset.
func _team_base() -> int:
	return 0 if coop.lobby_host != null else coop.lobby.players[0].id


## Why a pilot who is away has to go home now, or "".
func _why_home() -> String:
	if host_id == 0:
		return ""
	if coop.lobby == null or coop.lobby != _lobby:
		return _word("you_left") if coop.join_problem == "" else _word("lobby_closed").format({"reason": coop.join_problem})
	return "" if _lobby.find(host_id) != null else _word("teammate_left").format({"name": host_name})


## Starts the way to player `id`'s base, or home with 0; why it cannot, or "".
func _go(hub: HubWiringBase, id: int) -> String:
	var host: CoopLobbyPlayer = coop.lobby.find(id) if coop.lobby != null else null
	var card: BaseCard = coop.cards.of(coop.lobby, id) if host != null else null
	if id != 0 and card == null:
		return "player %d has no base to visit" % id
	var refused: String = hub.show_base(card)
	if refused == "":
		host_id = id
		host_name = host.name if host != null else ""
		_lobby = coop.lobby if id != 0 else null
		_notice = ""
	return refused


## The sign in the room; it changes with the base, under the full cover.
func _say(hub: HubWiringBase) -> void:
	if sign == null or hub.visit.phase == HubVisit.Phase.OUT:
		return
	if _notice_left <= 0.0:
		_notice = ""
	var said: String = _notice
	if host_id != 0:
		said = _word("base_of").format({"name": host_name})
	sign.say(said if hub.stations == null or hub.stations.in_use == "" else "")  # As every sign of the room (#1713).


func _row(key: String, action: String, name: String = "") -> Dictionary:
	return {"text": _word(key).format({"name": name}), "action": action, "enabled": action != ""}


func _word(key: String) -> String:
	return str(words.get(key, key))
