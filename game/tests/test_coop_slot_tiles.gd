extends RefCounted

## What the Co-op station's screen shows on its tiles (#2702 review, MP-4,
## MP-11): the lobby's slot tiles carry each player's guns and link, sent from
## the host's lobby to every joiner; the room code's colours and every pad key
## carry their colour's symbol, all sixteen different; and what the board
## draws on the real station face, read back from its Label3Ds, fits its
## tiles and spells the host's code.

const SHIP_PATH: String = "res://data/ships/default_ship.json"
const WEAPON_DIR: String = "res://data/weapons"
const ROLES_PATH: String = "res://data/crew/roles.json"
const TRIES: int = 400
## The station screen's face: `HubRoomParts.SCREEN_SIZE_M` less the look's inset.
const FACE: Vector2 = Vector2(0.344, 0.224)
## The smallest the tiles' words may be drawn for everyday names and guns.
const SMALLEST_FONT: int = 16


func test_a_joiner_hears_every_players_guns_and_link() -> String:
	var host: CoopLobby = CoopLobby.new()
	var noa: int = host.join("Noa", _ship(["pulse_cannon", "pulse_cannon"]))
	var tal: int = host.join("Tal", _ship(["needle_gun", "arc_lance"]))
	var dan: int = host.join("Dan", _ship([]))
	host.set_link(dan, CoopLobbyPlayer.LINK_SLOW)
	var client: CoopLobby = CoopLobby.new()
	var problem: String = client.apply(host.state_message(tal))
	if problem != "":
		return problem
	var seen: Array = client.players.map(func(player: CoopLobbyPlayer) -> Array: return [player.guns, player.link])
	if seen != [["pulse_cannon", CoopLobbyPlayer.LINK_HOST], ["needle_gun,arc_lance", CoopLobbyPlayer.LINK_GOOD],
			["", CoopLobbyPlayer.LINK_SLOW]]:
		return "the joiner heard %s" % [seen]
	if host.set_link(dan, CoopLobbyPlayer.LINK_SLOW) or not host.set_link(noa, CoopLobbyPlayer.LINK_GOOD):
		return "set_link said a change wrongly"
	var rows: CoopStationRows = CoopStationRows.new()
	var drawn: Dictionary = rows.drawing(CoopStationRows.LOBBY, null, client, false, "", "")
	var lines: Array = []
	for item: Dictionary in drawn["items"]:
		if str(item["id"]).begins_with("slot:"):
			lines.append(item["lines"])
	if lines[1] != ["You", "Needle Gun +1", "not ready", "Good link", "at home"] or lines[2][1] != "No guns" \
			or lines[2][3] != "Slow link" or lines[0][3] != "Host":
		return "the joiner's tiles read %s" % [lines]
	return ""


func test_a_link_turns_slow_and_back_without_flicker() -> String:
	var steps: Array = [[50.0, CoopLobbyPlayer.LINK_GOOD], [150.0, CoopLobbyPlayer.LINK_GOOD],
		[250.0, CoopLobbyPlayer.LINK_SLOW], [150.0, CoopLobbyPlayer.LINK_SLOW], [100.0, CoopLobbyPlayer.LINK_GOOD]]
	var link: int = CoopLobbyPlayer.LINK_GOOD
	for step: Array in steps:
		link = CoopLobbyPlayer.link_for(float(step[0]), link)
		if link != int(step[1]):
			return "after %d ms the link is %d, not %d" % [step[0], link, step[1]]
	return ""


func test_over_the_network_the_joiner_sees_the_host_and_its_own_good_link() -> String:
	var host: CoopLobbyHost = CoopLobbyHost.new()
	if host.start("Noa", _ship(["pulse_cannon"]), 0, "127.0.0.1", "127.0.0.1", 9) != "":
		return "the host could not open"
	var guest: CoopLobbyGuest = CoopLobbyGuest.new()
	guest.start("127.0.0.1", host.port, "Tal", _ship(["needle_gun"]))
	var heard: bool = false
	for tries: int in TRIES:
		host.poll(0.0)
		guest.poll()
		var players: Array[CoopLobbyPlayer] = guest.lobby.players
		if players.size() == 2 and players[0].guns == "pulse_cannon" and players[1].guns == "needle_gun" \
				and players[0].link == CoopLobbyPlayer.LINK_HOST and players[1].link == CoopLobbyPlayer.LINK_GOOD:
			heard = true
			break
		OS.delay_msec(2)
	var problem: String = "" if heard else "the joiner holds %s" % [guest.lobby.players.map(
		func(player: CoopLobbyPlayer) -> String: return "%s %s %d" % [player.name, player.guns, player.link])]
	guest.stop()
	host.stop()
	return problem


func test_a_link_that_changes_is_drawn_again_on_both_ends() -> String:
	var coop: CoopStation = CoopStation.new(_fitted)
	coop.beacon_address = "127.0.0.1"
	coop.beacon_port = 9
	coop.press(CoopStationRows.HOST)
	var guest: CoopLobbyGuest = CoopLobbyGuest.new()
	guest.start("127.0.0.1", coop.lobby_host.port, "Tal", _ship(["needle_gun"]))
	var problem: String = "the joiner never got in"
	for tries: int in TRIES:
		coop.poll(0.016)
		guest.poll()
		if guest.lobby.players.size() == 2 and coop.lobby.players.size() == 2:
			problem = ""
			break
		OS.delay_msec(2)
	if problem == "":
		problem = _relinked(coop, guest)
	guest.stop()
	coop.stop()
	return problem


## Sets the joiner's link to slow on both ends, as a slow spell would leave
## it, and lets the host rate it again (good, over 127.0.0.1): both ends must
## report the change, so the screen is drawn again; or why not.
static func _relinked(coop: CoopStation, guest: CoopLobbyGuest) -> String:
	var joiner: int = coop.lobby.players[1].id
	coop.lobby.set_link(joiner, CoopLobbyPlayer.LINK_SLOW)
	guest.lobby.find(joiner).link = CoopLobbyPlayer.LINK_SLOW
	coop.changed = false
	var guest_saw: bool = false
	for tries: int in TRIES:
		coop.poll(0.016)
		guest_saw = guest.poll() or guest_saw
		if coop.changed and guest_saw and guest.lobby.find(joiner).link == CoopLobbyPlayer.LINK_GOOD:
			return ""
		OS.delay_msec(2)
	return "after the link went back to good: the host's station changed %s, the guest saw a change %s, its link %d" % [
		coop.changed, guest_saw, guest.lobby.find(joiner).link]


func test_the_screen_shows_the_hosts_code_by_symbols_and_four_full_slots() -> String:
	var hub: HubText = _hub()
	var coop: CoopStation = CoopStation.new(_fitted)
	coop.beacon_address = "127.0.0.1"
	coop.beacon_port = 9
	hub.outside["coop"] = coop
	hub.choose_station("coop")
	coop.press(CoopStationRows.HOST)
	coop.room_code = "ACDEF"
	for name: String in ["Tal Ben Ari", "Dan", "Pilot 4"]:
		coop.lobby.join(name, _ship(["needle_gun", "arc_lance"]))
	var screen: Dictionary = HubScreenLook.load_file()
	var view: HubBoardView = HubBoardView.new(HubIcons.load_file(), screen, HubRoom.LAYER_BIT)
	view.show_drawing(hub.drawing(), [], 0, FACE)
	coop.stop()
	var symbols: Dictionary = {}
	for index: int in coop.rows_maker.colours.colours.size():
		symbols[str(coop.rows_maker.colours.colours[index]["symbol"])] = index
	var read: Array[int] = []
	for column: int in RoomColours.LENGTH:
		var texts: Array[String] = view.item_texts("code:%d" % column)
		read.append(symbols.get(texts[0], -1) if texts.size() == 1 else -1)
	var problem: String = ""
	if RoomColours.code_of(read) != "ACDEF":
		problem = "the code's tiles read %s, which is code '%s'" % [read, RoomColours.code_of(read)]
	elif view.item_texts("slot:1") != ["Tal Ben Ari", "Needle Gun +1", "not ready", "Good link", "at home"]:
		problem = "the second slot reads %s" % [view.item_texts("slot:1")]
	else:
		problem = _words_fit(view, screen)
	view.free()
	return problem


func test_every_pad_key_shows_its_own_symbol_on_screen() -> String:
	var rows: CoopStationRows = CoopStationRows.new()
	var pad: CoopCodePad = CoopCodePad.new()
	pad.press("c7")
	pad.press("c12")
	var screen: Dictionary = HubScreenLook.load_file()
	var view: HubBoardView = HubBoardView.new(HubIcons.load_file(), screen, HubRoom.LAYER_BIT)
	view.show_drawing(rows.drawing(CoopStationRows.TYPING, pad, null, false, "", ""), [], 0, FACE)
	var seen: Dictionary = {}
	for index: int in RoomColours.COUNT:
		var texts: Array[String] = view.item_texts("key:%d" % index)
		if texts.size() != 1 or texts[0] != str(rows.colours.colours[index]["symbol"]):
			view.free()
			return "the key for %s shows %s" % [rows.colours.colours[index]["name"], texts]
		seen[texts[0]] = true
	var typed: Array = view.item_texts("typed:0") + view.item_texts("typed:1")
	var problem: String = ""
	if seen.size() != RoomColours.COUNT:
		problem = "the 16 keys show %d different symbols" % seen.size()
	elif typed != [str(rows.colours.colours[7]["symbol"]), str(rows.colours.colours[12]["symbol"])]:
		problem = "the colours typed show %s" % [typed]
	else:
		problem = _words_fit(view, screen)
	view.free()
	return problem


## Why a word on a drawn tile runs past its tile's width or height, or is
## drawn under `smallest`; or "".
static func _words_fit(view: HubBoardView, screen: Dictionary, smallest: int = SMALLEST_FONT) -> String:
	for id: String in view.items:
		var spot: Node3D = view.items[id]
		var back: MeshInstance3D = spot.find_child("Back", false, false) as MeshInstance3D
		if back == null:
			continue
		var size: Vector3 = back.scale  # `HubFlat.box` scales a unit box.
		var labels: Array[Node] = spot.find_children("*", "Label3D", true, false)
		var height: float = 0.0
		for node: Node in labels:
			var label: Label3D = node as Label3D
			if label.font_size < smallest:
				return "tile %s draws '%s' at %d px" % [id, label.text, label.font_size]
			if HubCardWords.width(label.text, screen, label.font_size) > size.x:
				return "tile %s's '%s' is wider than its %.3f m" % [id, label.text, size.x]
			height += ThemeDB.fallback_font.get_height(label.font_size) * float(screen["pixel_size"])
		if height > size.y + 0.0005:
			return "tile %s's %d lines take %.3f m of its %.3f m" % [id, labels.size(), height, size.y]
	return ""


static func _ship(primary: Array[String]) -> String:
	var tuning: ShipTuning = ShipTuning.parse_json(FileAccess.get_file_as_string(SHIP_PATH))
	var loadout: ShipLoadout = ShipLoadout.from_data({"primary": primary})
	var texts: Dictionary = {}
	for id: String in primary:
		texts[id] = FileAccess.get_file_as_string("%s/%s.json" % [WEAPON_DIR, id])
	loadout.resolve(texts)
	return ReplayShipLines.ship_text(tuning, loadout)


static func _fitted() -> String:
	return _ship(["pulse_cannon"])


static func _hub() -> HubText:
	return HubText.new(HubModel.create(HubConfig.load_shipped(), Profile.new(),
		CrewRoles.parse_json(FileAccess.get_file_as_string(ROLES_PATH)),
		ComponentList.parse(_texts(ComponentList.COMPONENTS_DIR)), UpgradeTree.parse(_texts(UpgradeTree.UPGRADES_DIR)),
		Fitting.new(), JSON.parse_string(FileAccess.get_file_as_string(SHIP_PATH))))


static func _texts(dir: String) -> Dictionary:
	var texts: Dictionary = {}
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with(".json"):
			texts[file] = FileAccess.get_file_as_string(dir.path_join(file))
	return texts
