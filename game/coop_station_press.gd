class_name CoopStationPress
extends RefCounted

## What a press on each of the Co-op station's rows does (#2297), moved out of
## `CoopStation` to keep that file short (#3301). It finds the row's part of the
## station and leaves the work to it: `CoopStationJoin`, `CoopStationLobby`,
## `CoopStationRejoin`, the pad or the microphone.


## Acts on a row's `action` at the station's clock `now`; why it could not, or "".
static func act(station: CoopStation, action: String, now: float) -> String:
	station.ended = ""
	station.rejoin_gone = ""
	if action.begins_with(CoopStationRows.KEY):
		station.pad.press(action.trim_prefix(CoopStationRows.KEY))
		return ""
	if action.begins_with(CoopStationRows.MUTE):
		var id: int = int(action.trim_prefix(CoopStationRows.MUTE))
		station.muted[id] = not station.muted.get(id, false)
		if station.lobby != null:
			station.lobby.voice.inbox.mute(id, station.muted[id])  # Silent before the launch too (#3297).
		return ""
	if action.begins_with(CoopStationRows.JOIN_LAN):
		return CoopStationJoin.ask(station, action.trim_prefix(CoopStationRows.JOIN_LAN))
	match action:
		CoopStationRows.HOST:
			return CoopStationJoin.host(station)
		CoopStationRows.REJOIN:
			CoopStationRejoin.press(station, now)
		CoopStationRows.TYPE_CODE:
			station.pad.clear()
			station.show_screen(CoopStationRows.TYPING)
		CoopStationRows.JOIN_CODE:
			return CoopStationJoin.ask(station, station.pad.code()) if station.pad.code() != "" else ""
		CoopStationRows.BACK:
			station.show_screen(CoopStationRows.MENU)
		CoopStationRows.READY:
			CoopStationLobby.ready(station)
		CoopStationRows.KEPT_RUN:
			CoopStationLobby.kept_run(station)
		CoopStationRows.FRIENDLY_FIRE:
			CoopStationLobby.friendly_fire(station)
		CoopStationRows.LAUNCH:
			return CoopStationLobby.launch(station)
		CoopStationRows.MICROPHONE:
			station.microphone.ask()
		CoopStationRows.LEAVE:
			station.stop_lobby()
	return ""
