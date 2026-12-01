extends RefCounted

## The console's read-outs as pictures (#1686, playtest #1653, CMB-1, SLV-1,
## GFX-2, ARC-3, ARC-4): each weapon slot draws its weapon's icon with a fire
## mark, a secondary its rounds left from the simulation and an empty look at
## 0, the hold its part's icon, carried each kind's icon with a count, miners
## an icon with a count, and a cue still colours the cued line.


static func _weapon(file: String) -> WeaponDef:
	return WeaponDef.parse_json(FileAccess.get_file_as_string("res://data/weapons/%s.json" % file))


## A ship with a Pulse Cannon in primary 1, a Wisp Seeker in secondary 1 with
## `rounds` left and the second secondary empty, holding `held`.
static func _ship(rounds: int, held: String = "") -> ShipState:
	var ship: ShipState = ShipState.new()
	ship.primary_slots[0] = _weapon("pulse_cannon")
	ship.primary_ids[0] = "pulse_cannon"
	ship.secondary_slots[0] = _weapon("wisp_seeker")
	ship.secondary.ids[0] = "wisp_seeker"
	ship.secondary.ammo[0] = rounds
	if held != "":
		ship.hold = [held]
	return ship


static func _console() -> ConsoleReadouts:
	return ConsoleReadouts.new(CockpitSpec.for_preset(ComfortPresetFiles.load_number(1)).readouts)


static func _face(console: ConsoleReadouts, shows: String, slot: int = 0) -> ConsoleFace:
	return console.faces[console.readout_showing(shows, slot).id]


static func _view(console: ConsoleReadouts, shows: String, slot: int = 0) -> ConsoleFaceView:
	return console.face_view(console.readouts.find(console.readout_showing(shows, slot)))


func test_each_slot_draws_its_weapons_icon_and_a_fire_mark() -> String:
	var console: ConsoleReadouts = _console()
	console.show_values(ConsoleReadoutValues.take(_ship(8), null, null))
	var problem: String = ""
	var gun: ConsoleFace = _face(console, CockpitReadout.PRIMARY, 1)
	var seeker: ConsoleFace = _face(console, CockpitReadout.SECONDARY, 1)
	var none: ConsoleFace = _face(console, CockpitReadout.PRIMARY, 2)
	if gun.icon_keys() != ["weapon/pulse_cannon"] or not gun.mark or not _view(console, CockpitReadout.PRIMARY, 1).has_mark():
		problem = "primary 1 draws %s, mark %s" % [gun.icon_keys(), gun.mark]
	elif seeker.icon_keys() != ["weapon/wisp_seeker"] or not seeker.mark:
		problem = "secondary 1 draws %s, mark %s" % [seeker.icon_keys(), seeker.mark]
	elif none.icon_keys() != [ConsoleReadoutLook.EMPTY_SLOT] or none.mark or not none.is_idle():
		problem = "an empty slot draws %s, mark %s" % [none.icon_keys(), none.mark]
	elif not console.look.hub_icons.has_icon("weapon", "pulse_cannon"):
		problem = "the home base has no Pulse Cannon icon to draw"
	elif _view(console, CockpitReadout.PRIMARY, 1).icon_nodes()[0].part_count() \
			!= (console.look.icon("weapon/pulse_cannon")["parts"] as Array).size():
		problem = "primary 1's icon is not the home base's Pulse Cannon"
	console.free()
	return problem


func test_a_secondary_draws_rounds_left_from_the_simulation_and_an_empty_look_at_zero() -> String:
	var console: ConsoleReadouts = _console()
	var problem: String = ""
	var index: int = console.readouts.find(console.readout_showing(CockpitReadout.SECONDARY, 1))
	var readout: CockpitReadout = console.readouts[index]
	for rounds: int in [8, 3, 1, 0]:
		console.show_values(ConsoleReadoutValues.take(_ship(rounds), null, null))
		var face: ConsoleFace = console.faces[readout.id]
		var view: ConsoleFaceView = console.face_view(index)
		var color: Color = view.count_labels()[0].modulate
		var icon: Color = view.icon_nodes()[0].part_colors()[0]
		var full_icon: Color = console.look.icon("weapon/wisp_seeker")["color"]
		if problem != "":
			break
		if face.counts() != [str(rounds)] or view.count_labels()[0].text != str(rounds):
			problem = "%d rounds draw %s" % [rounds, face.counts()]
		elif rounds > 0 and (color != readout.color or icon != full_icon or not face.mark):
			problem = "%d rounds draw in %s with icon %s, mark %s" % [rounds, color, icon, face.mark]
		elif rounds == 0 and (color != console.look.empty_rounds_color or icon == full_icon or face.mark):
			problem = "no rounds draw in %s with icon %s, mark %s" % [color, icon, face.mark]
	# The empty second secondary, and a weapon using no rounds, draw no number.
	if problem == "" and not _face(console, CockpitReadout.SECONDARY, 2).counts().is_empty():
		problem = "an empty secondary slot draws a number"
	var ship: ShipState = _ship(0)
	ship.secondary_slots[1] = _weapon("needle_gun")
	if problem == "" and ConsoleReadoutValues.take(ship, null, null).rounds != [0, -1]:
		problem = "rounds read %s, not [0, -1]" % [ConsoleReadoutValues.take(ship, null, null).rounds]
	console.free()
	return problem


func test_the_hold_carried_and_miners_draw_icons_with_counts() -> String:
	var console: ConsoleReadouts = _console()
	var values: ConsoleReadoutValues = ConsoleReadoutValues.take(_ship(8, "glass_core_shield"), null, null)
	values.carried_counts = {"cell_salts": 3, "core_glass": 1}
	values.miners = 2
	console.show_values(values)
	var problem: String = ""
	var held: ConsoleFace = _face(console, CockpitReadout.HELD)
	var carried: ConsoleFace = _face(console, CockpitReadout.CARRIED)
	var miners: ConsoleFace = _face(console, CockpitReadout.MINERS)
	if held.icon_keys() != ["part_family/shield"] or not held.counts().is_empty():
		problem = "a held shield part draws %s %s" % [held.icon_keys(), held.counts()]
	elif carried.icon_keys() != ["component/cell_salts", "component/core_glass"] or carried.counts() != ["3", "1"]:
		problem = "carried draws %s %s" % [carried.icon_keys(), carried.counts()]
	elif miners.icon_keys() != [ConsoleReadoutLook.MINER] or miners.counts() != ["2"]:
		problem = "miners draws %s %s" % [miners.icon_keys(), miners.counts()]
	elif _view(console, CockpitReadout.CARRIED).count_labels().size() != 2:
		problem = "carried has %d numbers drawn" % _view(console, CockpitReadout.CARRIED).count_labels().size()
	values = ConsoleReadoutValues.take(_ship(8, "needle_gun"), null, null)
	values.carried_counts = {"cell_salts": 3, "core_glass": 1, "scrap_alloy": 4, "circuit_shards": 2}
	console.show_values(values)
	held = _face(console, CockpitReadout.HELD)
	carried = _face(console, CockpitReadout.CARRIED)
	var most: int = int(console.look.numbers["carried_max"])
	if problem == "" and held.icon_keys() != ["weapon/needle_gun"]:
		problem = "a held weapon draws %s" % [held.icon_keys()]
	elif problem == "" and (carried.items.size() != most or carried.counts().back() != "+%d" % (4 - most + 1)):
		problem = "four kinds draw %s %s with room for %d" % [carried.icon_keys(), carried.counts(), most]
	console.show_values(ConsoleReadoutValues.new())
	if problem == "" and (not _face(console, CockpitReadout.HELD).is_idle() or not _face(console, CockpitReadout.CARRIED).is_idle()):
		problem = "an empty hold or nothing carried is not the empty look"
	console.free()
	return problem


func test_a_number_changing_does_not_rebuild_the_icons() -> String:
	var console: ConsoleReadouts = _console()
	console.show_values(ConsoleReadoutValues.take(_ship(8), null, null))
	var view: ConsoleFaceView = _view(console, CockpitReadout.SECONDARY, 1)
	var before: int = view.rebuilds
	console.show_values(ConsoleReadoutValues.take(_ship(7), null, null))
	var after_count: int = view.rebuilds
	console.show_values(ConsoleReadoutValues.take(_ship(0), null, null))
	var after_empty: int = view.rebuilds
	console.free()
	if after_count != before:
		return "a round fired rebuilt the icons"
	if after_empty != before + 1:
		return "running out did not redraw the icon dim (%d rebuilds)" % (after_empty - before)
	return ""


func test_a_cue_colours_the_cued_lines_numbers_and_caption_only() -> String:
	var console: ConsoleReadouts = _console()
	var values: ConsoleReadoutValues = ConsoleReadoutValues.take(_ship(8), null, null)
	values.carried_counts = {"cell_salts": 3}
	values.cue_color = Color(0.35, 1.0, 0.45)
	values.cued[CockpitReadout.CARRIED] = "+1 Cell Salts: 3"
	console.show_values(values)
	var carried: int = console.readouts.find(console.readout_showing(CockpitReadout.CARRIED))
	var seeker: int = console.readouts.find(console.readout_showing(CockpitReadout.SECONDARY, 1))
	var problem: String = ""
	if console.face_view(carried).count_labels()[0].modulate != values.cue_color \
			or console.caption_label(carried).modulate != values.cue_color:
		problem = "the cued Carried line is not in the cue colour"
	elif console.face_view(seeker).count_labels()[0].modulate == values.cue_color \
			or console.caption_label(seeker).modulate == values.cue_color:
		problem = "an uncued line took the cue colour"
	elif console.shown[console.readouts[carried].id] != "+1 Cell Salts: 3":
		problem = "the cue's words are not what Carried stands for"
	console.free()
	return problem


func test_feeding_pictures_writes_nothing_back() -> String:
	var ship: ShipState = _ship(5, "needle_gun")
	var before: String = var_to_str([ship.hold, ship.primary_ids, ship.secondary.ammo, ship.secondary.ids])
	var console: ConsoleReadouts = _console()
	var values: ConsoleReadoutValues = ConsoleReadoutValues.take(ship, null, null)
	console.show_values(values)
	values.rounds[0] = 0
	values.primary_ids[0] = "needle_gun"
	console.free()
	if var_to_str([ship.hold, ship.primary_ids, ship.secondary.ammo, ship.secondary.ids]) != before:
		return "drawing the console or changing its copies changed the ship"
	return ""
