extends RefCounted

## Secondaries as salvage outside the slotting itself (#1646): the replay
## format that records a catalogue holding them (ARC-2), the slot popup that
## opens for a full pair of secondary slots and says "secondary", the hold
## row's word and the hold message for a secondary slotting.

const SalvageTest := preload("res://tests/test_secondary_salvage.gd")
const BREAKER: String = "breaker_charge"
const SEEKER: String = "wisp_seeker"
const PULSE: String = "pulse_cannon"


func _replay_with_secondary_part() -> Replay:
	var replay: Replay = Replay.new(5, 1)
	replay.parts[PULSE] = SalvageTest._weapon(PULSE)
	replay.parts[BREAKER] = SalvageTest._weapon(BREAKER)
	var input: ShipInput = ShipInput.new()
	var inputs: Array[ShipInput] = [input]
	replay.add_tick(inputs)
	return replay


func test_a_secondary_part_line_writes_version_25_and_reads_back() -> String:
	var text: String = _replay_with_secondary_part().to_text()
	if not text.begins_with("%s %d" % [Replay.FORMAT_NAME, ReplayPartLines.SECONDARY_PART_VERSION]):
		return "written as '%s'" % text.get_slice("\n", 0)
	var read: Replay = Replay.from_text(text)
	if read.error != "":
		return read.error
	if not read.parts.has(BREAKER) or not read.parts[BREAKER].is_secondary() \
			or read.parts[BREAKER].ammo_start != SalvageTest._weapon(BREAKER).ammo_start:
		return "the part read back is %s" % [read.parts.get(BREAKER)]
	return ""


func test_an_older_version_rejects_a_secondary_part_line() -> String:
	var text: String = _replay_with_secondary_part().to_text()
	var older: String = text.replace("%s %d" % [Replay.FORMAT_NAME, ReplayPartLines.SECONDARY_PART_VERSION],
		"%s %d" % [Replay.FORMAT_NAME, ReplayPartLines.SECONDARY_PART_VERSION - 1])
	var read: Replay = Replay.from_text(older)
	if not read.error.contains("format version %d" % ReplayPartLines.SECONDARY_PART_VERSION):
		return "a version 24 secondary part line gave '%s'" % read.error
	return ""


func test_a_primary_only_catalogue_keeps_its_older_version() -> String:
	var replay: Replay = Replay.new(5, 1)
	replay.parts[PULSE] = SalvageTest._weapon(PULSE)
	var inputs: Array[ShipInput] = [ShipInput.new()]
	replay.add_tick(inputs)
	var first: String = replay.to_text().get_slice("\n", 0)
	if first == "%s %d" % [Replay.FORMAT_NAME, ReplayPartLines.SECONDARY_PART_VERSION]:
		return "a primary-only catalogue was written as '%s'" % first
	return ""


func test_the_popup_opens_for_full_secondaries_only_with_a_secondary_held() -> String:
	var sim: Sim = SalvageTest._sim([PULSE, ""], [SEEKER, SEEKER], BREAKER)
	var ship: ShipState = sim.ships[0]
	if not SlotPopupInput.held_secondary(ship, sim):
		return "the held breaker charge was not seen as a secondary"
	if not SlotPopupInput.can_choose(ship, true):
		return "the popup cannot open with both secondaries full"
	if SlotPopupInput.can_choose(ship, false):
		return "a primary part would open the popup with a primary slot empty"
	var step: SlotPopupInput = SlotPopupInput.new()
	var click: ShipInput = ShipInput.new(Vector3i.ZERO, Vector3i.ZERO, false, false, false, true)
	step.filter(click, Vector2.ZERO, ship, 0, false, false, true)
	if not step.is_open or not step.for_secondary:
		return "the click left the popup open %s, for a secondary %s" % [step.is_open, step.for_secondary]
	var gap: Sim = SalvageTest._sim([PULSE, PULSE], [SEEKER, ""], BREAKER)
	if SlotPopupInput.can_choose(gap.ships[0], true):
		return "the popup would open with a secondary slot empty"
	return ""


func test_the_popup_says_secondary_for_a_secondary_part() -> String:
	var popup: SlotPopup = SlotPopup.new(SlotPopupLook.load_file())
	popup.show_open(true, null, true)
	var words: String = popup.left_label.text + " " + popup.right_label.text
	var primary: String = ""
	popup.show_open(true, null, false)
	primary = popup.left_label.text + " " + popup.right_label.text
	popup.free()
	# The secondary read-outs' labels, SEC 2 and SEC 1, name the slots (#1799).
	if not (words.contains("SEC 2") and words.contains("SEC 1")):
		return "the secondary choices read '%s'" % words
	if primary.contains("SEC"):
		return "the primary choices read '%s'" % primary
	return ""


func test_the_hold_row_names_a_secondary() -> String:
	var label: Label3D = Label3D.new()
	var row: StatusPanelHoldRow = StatusPanelHoldRow.new(label, 1.0)
	row.show_part(BREAKER, true)
	var secondary: String = label.text
	row.show_part(PULSE, false)
	var primary: String = label.text
	row.show_part("", true)
	var empty: String = label.text
	label.free()
	if not secondary.contains(BREAKER) or not secondary.contains(StatusPanelHoldRow.SECONDARY_WORD):
		return "a held secondary reads '%s'" % secondary
	if primary.contains(StatusPanelHoldRow.SECONDARY_WORD) or empty != StatusPanel.HOLD_EMPTY:
		return "a primary reads '%s', an empty hold '%s'" % [primary, empty]
	return ""


func test_slotting_a_secondary_is_told_as_slotted_not_dumped() -> String:
	var messages: HoldMessages = HoldMessages.new()
	var full: Array[String] = [PULSE, PULSE]
	var held: Array[String] = [BREAKER]
	var empty: Array[String] = []
	messages.update(held, full, 0, ["", ""] as Array[String])
	var said: String = messages.update(empty, full, 0, [BREAKER, ""] as Array[String])
	if messages.reason != HoldMessages.REASON_SLOTTED or said != HoldMessages.SLOTTED % BREAKER:
		return "slotting a secondary said '%s' (%s)" % [said, messages.reason]
	messages.update(held, full, 0, [SEEKER, SEEKER] as Array[String])
	said = messages.update(empty, full, 0, [SEEKER, SEEKER] as Array[String])
	if messages.reason != HoldMessages.REASON_DUMPED:
		return "a dump with both secondaries full said '%s'" % said
	messages.update(held, ["", ""] as Array[String], 0, [SEEKER, SEEKER] as Array[String])
	said = messages.update(empty, ["", ""] as Array[String], 0, [BREAKER, SEEKER] as Array[String])
	if messages.reason != HoldMessages.REASON_REPLACED or said != HoldMessages.SLOTTED_DROPPED % [BREAKER, SEEKER]:
		return "replacing a secondary said '%s' (%s)" % [said, messages.reason]
	return ""


func test_a_fitted_secondary_joins_only_a_catalogue_that_holds_secondaries() -> String:
	var loadout: ShipLoadout = ShipLoadout.new()
	loadout.set_slot("secondary", 0, BREAKER, SalvageTest._weapon(BREAKER))
	var older: Dictionary[String, WeaponDef] = {PULSE: SalvageTest._weapon(PULSE)}
	if SpawnLoader.with_loadout_weapons(older, loadout).has(BREAKER):
		return "a fitted secondary joined a catalogue recorded before secondaries dropped"
	var newer: Dictionary[String, WeaponDef] = {PULSE: SalvageTest._weapon(PULSE), SEEKER: SalvageTest._weapon(SEEKER)}
	if not SpawnLoader.with_loadout_weapons(newer, loadout).has(BREAKER):
		return "a fitted secondary missing from a catalogue with secondaries was left out"
	return ""
