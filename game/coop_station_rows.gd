class_name CoopStationRows
extends RefCounted

## The rows the base's Co-op station shows (#2297, MP-4, MP-5, CRW-2): the
## first screen (host, join with a code, the games heard on this network), the
## colour pad's screen (#2702: a room code is typed and shown as colours,
## `RoomColours`, each row naming its colour) and the lobby (the room code for the host, each player
## with their ready mark, the ready toggle, the host's choice of run (#3211),
## friendly fire switch (#2744) and launch, leave). Tiles tell every player which
## run will be launched and how friendly fire is set (`CoopStationTiles`), since the screen shows only a few rows at a time. Rows
## are worked out afresh from the lobby, the network list and the pad on every
## call, so a change in any of them shows on the next frame.
##
## The words are data (`data/coop/station.json`, ARC-4). Each row is
## {"text", "action", "enabled"} and, where it helps, "detail" (why it is off);
## the station's view draws them like the other stations' rows and sends the
## pressed row's action back. It sits beside `main.gd` because it reads the
## net layer's lobby for the view, which may not. It writes nothing: not the
## lobby, not the simulation (MP-2, ARC-3).

const LABELS_PATH: String = "res://data/coop/station.json"
const MENU: String = "menu"
const TYPING: String = "typing"
const LOBBY: String = "lobby"
## Asked to join a game and waiting to be let in (#2297 part 2).
const JOINING: String = "joining"
## Row actions; a network game's row carries its address and port after JOIN_LAN.
const HOST: String = "host"
## Back into the game this player dropped out of (#2393).
const REJOIN: String = "rejoin"
const TYPE_CODE: String = "type_code"
const JOIN_LAN: String = "join_lan:"
const JOIN_CODE: String = "join_code"
const BACK: String = "back"
const READY: String = "ready"
## The host's choice between a new run and the kept one (#3211).
const KEPT_RUN: String = "kept_run"
## The host's switch: whether players' shots hit each other (#2744).
const FRIENDLY_FIRE: String = "friendly_fire"
const LAUNCH: String = "launch"
## Asks for the talk microphone (#3271).
const MICROPHONE: String = "microphone"
const LEAVE: String = "leave"
## The words for a co-op game that ended early (`CoopHomeWords`, #3208): the level
## was not banked, what the team brought out is kept, or it never started.
const ENDED_EARLY: String = "ended_early"
const ENDED_KEPT: String = "ended_kept"
const NOT_STARTED: String = "not_started"
## A colour pad key's row carries the key after KEY; a player's mute toggle
## their lobby id after MUTE.
const KEY: String = "key:"
const MUTE: String = "mute:"

var labels: Dictionary = {}
## The room code's colours and their names (#2702).
var colours: RoomColours = RoomColours.load_file()
## The label of the lobby's microphone row (`CoopStationMicrophone.words`); "" for no row.
var microphone: String = ""
## The deal at a transfer terminal that an earlier lobby cut and this one settled, as
## `CoopDealWords.later` has it; {} for none (#3337).
var settled_deal: Dictionary = {}
## Why the labels could not be read; empty when they were.
var error: String = ""


func _init(path: String = LABELS_PATH) -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		error = "%s is not a JSON object" % path
		return
	labels = parsed


## The rows of `screen` (MENU, TYPING or LOBBY). `lan` is `LanListener.hosts()`,
## `room_code` the host's code ("" while it is on its way), `hosting` whether
## this player hosts `lobby`. `muted` holds the lobby ids this player muted;
## `no_server` says no room-code server is set, so only this network can join;
## `joining` names the game asked for while JOINING, and `join_problem` why
## it could not be joined or ended. `rejoin_seconds` above 0 offers Rejoin
## with that much time left (#2393); `rejoin_gone` says why the offer went (#2963).
## `ended` is why the last game ended early, told in the words `ended_words`.
## `kept` is the team run kept on this headset (#3211).
func rows(screen: String, lan: Array[Dictionary] = [], pad: CoopCodePad = null, lobby: CoopLobby = null,
		hosting: bool = false, room_code: String = "", muted: Dictionary = {}, no_server: bool = false,
		joining: String = "", join_problem: String = "", ended: String = "",
		rejoin_seconds: int = 0, rejoin_gone: String = "", ended_words: String = ENDED_EARLY,
		kept: CoopStationKept = null) -> Array[Dictionary]:
	match screen:
		MENU:
			var menu: Array[Dictionary] = _menu(lan)
			if rejoin_seconds > 0:  # First, so the selection starts on it (#2393).
				menu.push_front(_row("rejoin", REJOIN, true, {"minutes": rejoin_seconds / 60,
					"seconds": "%02d" % (rejoin_seconds % 60)}))
			if rejoin_gone != "":
				menu.push_front(_row("rejoin_gone", "", false, {"reason": rejoin_gone}))
			if ended != "":
				menu.push_front(_row(ended_words, "", false, {"reason": ended}))
			return menu
		TYPING:
			return _typing(pad if pad != null else CoopCodePad.new())
		LOBBY:
			var shown: Array[Dictionary] = _lobby(lobby if lobby != null else CoopLobby.new(), hosting, room_code, muted,
				no_server, kept)
			if ended != "":  # A launch led to no game (#3331): why, and Ready under it, where the selection starts.
				var ready: Array[Dictionary] = shown.filter(func(row: Dictionary) -> bool: return row["action"] == READY)
				shown = shown.filter(func(row: Dictionary) -> bool: return row["action"] != READY)
				shown = [_row(ended_words, "", false, {"reason": ended})] as Array[Dictionary] + ready + shown
			return shown
		JOINING:
			var game: String = joining if joining.contains(":") else colours.names_of(RoomColours.of_code(joining))
			var asked: Dictionary = _row("joining", "", false, {"game": game})
			if join_problem != "":
				asked = _row("join_failed", "", false, {"game": game, "reason": join_problem})
			return [asked, _row("back", LEAVE)]
	return []


func _menu(lan: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = [_row("host", HOST), _row("type_code", TYPE_CODE), _row("local_title", "", false)]
	if lan.is_empty():
		out.append(_row("local_none", "", false))
	for host: Dictionary in lan:
		var key: String = "local_row"
		if int(host.get("protocol", -1)) != NetMessages.PROTOCOL_VERSION:
			key = "local_other_build"
		elif not bool(host.get("joinable", false)):
			key = "local_full"
		out.append(_row(key, "%s%s:%d" % [JOIN_LAN, host.get("address", ""), int(host.get("port", 0))],
			key == "local_row", {"name": host.get("name", ""), "players": host.get("players", 0),
				"max": host.get("max_players", 0)}))
	return out


func _typing(pad: CoopCodePad) -> Array[Dictionary]:
	var shown: Array[String] = []
	for place: int in RoomColours.LENGTH:
		shown.append(colours.names_of([pad.typed[place]] as Array[int]) if place < pad.typed.size() \
			else _text("typed_blank", {}))
	var join: Dictionary = _row("join", JOIN_CODE, pad.code() != "")
	if pad.code() == "":
		join["detail"] = _text("wrong_length", {"length": RoomColours.LENGTH})
	var out: Array[Dictionary] = [_row("typed", "", false, {"typed": ", ".join(shown)}), join, _row("back", BACK)]
	# One row per key, after Join and Back so those stay in reach; a key that
	# can take nothing more (a colour already typed, or a whole code) is off,
	# so the selection skips it.
	for key: String in CoopCodePad.keys():
		var colour_name: String = colours.names_of([CoopCodePad.colour_of(key)] as Array[int]) if key != CoopCodePad.DELETE else ""
		out.append(_row("delete" if key == CoopCodePad.DELETE else "key", KEY + key, pad.takes(key), {"key": colour_name}))
	return out


func _lobby(lobby: CoopLobby, hosting: bool, room_code: String, muted: Dictionary,
		no_server: bool, kept: CoopStationKept) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if hosting and no_server:
		out.append(_row("room_code_local", "", false))
	elif hosting:
		out.append(_row("room_code", "", false, {"code": colours.names_of(RoomColours.of_code(room_code))}) \
			if room_code != "" \
			else _row("room_code_waiting", "", false))
	for player: CoopLobbyPlayer in lobby.players:
		out.append(_row("player_you" if player.id == lobby.my_id else "player", "", false, {"name": player.name,
			"state": _text("ready" if player.ready else "not_ready", {})}))
		if player.id != lobby.my_id:  # Voice: each other player can be muted here (#2310).
			out.append(_row("unmute" if muted.get(player.id, false) else "mute", MUTE + str(player.id), true,
				{"name": player.name}))
	var me: CoopLobbyPlayer = lobby.find(lobby.my_id)
	if me != null:
		out.append(_row("mark_not_ready" if me.ready else "mark_ready", READY))
	if hosting and kept != null and kept.offered():
		out.append(_row("launch_new_run" if lobby.kept_level > 0 else "launch_kept_run", KEPT_RUN, true,
			{"level": kept.next_level, "levels": kept.levels}))
	elif hosting and kept != null and kept.problem != "":
		# Kept on, so that the selection stops on it and its reason shows: the lobby has room for two lines.
		var refused: Dictionary = _row("kept_refused", KEPT_RUN)
		refused["detail"] = _text(kept.problem, {})
		out.append(refused)
	if hosting:
		# After Ready, so the selection never starts on it and it is not switched by chance.
		out.append(_row("turn_friendly_fire_off" if lobby.friendly_fire else "turn_friendly_fire_on", FRIENDLY_FIRE))
		var launch: Dictionary = _row("gathering" if lobby.gather.on else "launch", LAUNCH, lobby.launch_problem() == "")
		if not launch["enabled"]:
			launch["detail"] = lobby.launch_problem()
		out.append(launch)
	if microphone != "":
		out.insert(_place_over_ready(out), _microphone_row())
	if not settled_deal.is_empty():
		out.insert(_place_over_ready(out), _row("deal_" + str(settled_deal["end"]), "", false, {"name": settled_deal["name"]}))
	out.append(_row("leave", LEAVE))
	return out


## Whether the microphone may be used; a press asks for it unless it may (#3271).
func _microphone_row() -> Dictionary:
	var row: Dictionary = _row(microphone, MICROPHONE, microphone != CoopStationMicrophone.ALLOWED)
	if microphone == CoopStationMicrophone.CLOSED:
		row["detail"] = _text("microphone_settings", {})
	return row


## Over the ready row: the lobby shows the selected row and the one above it, and
## every pilot stops on Ready before a launch.
func _place_over_ready(rows_so_far: Array[Dictionary]) -> int:
	for index: int in rows_so_far.size():
		if rows_so_far[index]["action"] == READY:
			return index
	return rows_so_far.size()


## The tiles under `screen`'s rows (`CoopStationTiles`); `selected` is the
## selected row's action.
func drawing(screen: String, pad: CoopCodePad, lobby: CoopLobby, hosting: bool, room_code: String,
		selected: String) -> Dictionary:
	return CoopStationTiles.drawing(screen, labels, colours, pad, lobby, hosting, room_code, selected)


func _row(key: String, action: String, enabled: bool = true, values: Dictionary = {}) -> Dictionary:
	return {"text": _text(key, values), "action": action, "enabled": enabled and action != ""}


func _text(key: String, values: Dictionary) -> String:
	return String(labels.get(key, key)).format(values)
