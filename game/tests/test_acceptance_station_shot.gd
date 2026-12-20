extends RefCounted

## The picture of a station's screen with the item's card under it (#2717,
## DEV-6, CRW-2): a card whose words are missing fails by name, the camera looks
## between the screen and its panel, and only a card that shows is judged. That
## real words pass needs a drawn run: no letters are built on a headless display.

const FINE: Dictionary = {"seen": 1.0, "stddev": 0.3, "colours": 40, "flat": false}
const FLAT: Dictionary = {"seen": 1.0, "stddev": 0.0, "colours": 1, "flat": true}


static func _worded(part: Dictionary, words: String) -> Dictionary:
	var made: Dictionary = part.duplicate()
	made["words"] = words
	return made


static func _label(parent: Node3D, text: String, shown: bool) -> Label3D:
	var label: Label3D = Label3D.new()
	label.text = text
	label.visible = shown
	parent.add_child(label)
	return label


func test_the_card_s_flat_words_fail_the_picture_by_name() -> String:
	var parts: Dictionary = {AcceptanceBoardShot.BOARD: FINE, AcceptanceBoardShot.TITLE: FINE}
	var found: Array[Dictionary] = [_worded(FINE, "Needle Gun"), _worded(FLAT, "Need"), _worded(FINE, "Have")]
	parts[AcceptanceBoardShot.CARD] = AcceptanceBoardShot.plainest(found)
	var flat: String = AcceptanceBoardShot.problem(parts)
	parts[AcceptanceBoardShot.CARD] = AcceptanceBoardShot.plainest([found[0], found[2]] as Array[Dictionary])
	var fine: String = AcceptanceBoardShot.problem(parts)
	if not flat.contains("\"Need\" on the card is one flat colour") or fine != "":
		return "a flat word gave '%s', none flat '%s'" % [flat, fine]
	return ""


func test_words_out_of_the_picture_and_a_card_without_words_fail() -> String:
	var parts: Dictionary = {AcceptanceBoardShot.BOARD: FINE, AcceptanceBoardShot.TITLE: FINE}
	var unseen: Array[Dictionary] = [_worded(FLAT, "Need"), {"seen": 0.1, "words": "Built"}]
	parts[AcceptanceBoardShot.CARD] = AcceptanceBoardShot.plainest(unseen)
	var cut_off: String = AcceptanceBoardShot.problem(parts)
	parts[AcceptanceBoardShot.CARD] = AcceptanceBoardShot.plainest([] as Array[Dictionary])
	var bare: String = AcceptanceBoardShot.problem(parts)
	return "" if cut_off.contains("only 10% of \"Built\"") and bare.contains("only 0%") \
		else "words cut off gave '%s', a card without words '%s'" % [cut_off, bare]


func test_a_flat_title_is_told_before_the_card() -> String:
	var got: String = AcceptanceBoardShot.problem({AcceptanceBoardShot.BOARD: FINE, AcceptanceBoardShot.TITLE: FLAT,
		AcceptanceBoardShot.CARD: _worded(FLAT, "Need")})
	return "" if got.contains("the board's title is one flat") else "a flat title gave '%s'" % got


func test_only_the_words_shown_on_the_card_are_measured() -> String:
	var card: Node3D = Node3D.new()
	var row: Node3D = Node3D.new()
	row.visible = false
	card.add_child(row)
	_label(card, "Hidden", false)
	_label(row, "In a hidden row", true)
	_label(card, "  ", true)
	var need: Label3D = _label(card, "Need", true)
	var found: Array[Label3D] = AcceptanceBoardShot.shown_words(card)
	var right: bool = found.size() == 1 and found[0] == need
	var said: Array = found.map(func(label: Label3D) -> String: return label.text)
	card.free()
	return "" if right else "it found %s" % [said]


func test_the_camera_looks_between_the_screen_and_its_panel() -> String:
	var template: Dictionary = HubStationTemplate.load_file()
	var face: Vector2 = Vector2(0.34, 0.22)
	var panel: Rect2 = HubStationTemplate.panel_rect(template)
	var at: Vector2 = AcceptanceStationShot.aim(face, template)
	var above: float = face.y * 0.5 - at.y
	var below: float = at.y - minf(panel.position.y, -face.y * 0.5)
	return "" if is_equal_approx(above, below) and at.y < 0.0 else "it looks at %s, %.3f m from the top, %.3f from the foot" % [
		at, above, below]


func test_only_a_card_that_shows_is_found() -> String:
	var screen: Node3D = Node3D.new()
	var view: Node3D = Node3D.new()
	screen.add_child(view)
	var card: HubItemCardView = HubItemCardView.new(HubIcons.load_file(), HubScreenLook.load_file(), HubRoom.LAYER_BIT)
	view.add_child(card)
	var hidden: HubItemCardView = AcceptanceStationShot.card_on(screen)  # A card is made hidden.
	card.visible = true
	var shown: HubItemCardView = AcceptanceStationShot.card_on(screen)
	view.visible = false
	var under_hidden: HubItemCardView = AcceptanceStationShot.card_on(screen)
	screen.free()
	return "" if hidden == null and shown == card and under_hidden == null \
		else "found %s hidden, %s shown, %s under a hidden view" % [hidden, shown, under_hidden]
