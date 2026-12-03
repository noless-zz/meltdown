extends RefCounted

## The card's comparison row and what it gives up when short of room (#1744,
## CRW-2, CRF-3, ARC-4): the compare row stands between what the item does and
## what it needs, inside the card box; the template names the order in which
## sources, numbers and comparison lines are given up, and the card follows it;
## a template that leaves one out or names one twice is refused.


static func _card() -> Dictionary:
	return {"name": "Test Shield", "numbers": ["Shield +40%", "Recharge +20%"], "state": HubTreeView.LOCKED,
		"status": "1 more Cell Salts", "can_craft": false,
		"compare": ["Vs fitted: Shield 57.5 to 70 (+12.5)", "Vs default: Shield 50 to 70 (+20)"], "costs": [
			{"icon": {"group": "component", "id": "cell_salts"}, "have": 2, "need": 3, "short": true,
				"sources": [{"icon": {"group": "source", "id": "glider"}, "caption": "Glider, lv 1+", "missing": false},
					{"icon": {"group": "source", "id": "hauler"}, "caption": "Hauler, lv 1+", "missing": false}]}]}


static func _view(template: Dictionary) -> HubItemCardView:
	return HubItemCardView.new(HubIcons.load_file(), HubScreenLook.load_file(), 1, template)


static func _row(card: HubItemCardView, kind: String) -> Dictionary:
	for row: Dictionary in card.rows():
		if row["kind"] == kind:
			return row
	return {}


func test_the_compare_row_stands_after_does_and_inside_the_box() -> String:
	var template: Dictionary = HubStationTemplate.load_file()
	var card: HubItemCardView = _view(template)
	card.show_card(_card())
	var does: Dictionary = _row(card, "does")
	var compare: Dictionary = _row(card, "compare")
	var needs: Dictionary = _row(card, "needs")
	var box: Rect2 = HubStationTemplate.card_rect(template).grow(0.0001)
	var problem: String = ""
	if card.compared().is_empty() or card.compared() != (_card()["compare"] as Array).slice(0, card.compared().size()):
		problem = "the card compares %s" % [card.compared()]
	elif float(compare["top"]) - float(compare["bottom"]) <= 0.0:
		problem = "the compare row is %s" % compare
	elif float(compare["top"]) > float(does["bottom"]) + 0.0001 or float(needs["top"]) > float(compare["bottom"]) + 0.0001:
		problem = "the rows overlap: does %s, compare %s, needs %s" % [does, compare, needs]
	elif float(compare["top"]) > box.end.y or float(compare["bottom"]) < box.position.y:
		problem = "the compare row %s leaves the box %s" % [compare, box]
	elif not card.words().has("\n".join(PackedStringArray(card.compared()))):
		problem = "the card's words %s do not carry the comparison" % [card.words()]
	card.free()
	return problem


func test_a_short_card_gives_up_in_the_templates_order() -> String:
	var template: Dictionary = HubStationTemplate.load_file()
	# A box so low that something must go: room for about five lines.
	template["card_bottom_m"] = float(template["card_top_m"]) - 0.1
	var shipped: HubItemCardView = _view(template)
	shipped.show_card(_card())
	var flipped: Dictionary = template.duplicate()
	flipped["give_up"] = ["compare", "sources", "numbers"] as Array[String]
	var other: HubItemCardView = _view(flipped)
	other.show_card(_card())
	var most: int = int(template["most_sources"])
	var problem: String = ""
	if template["give_up"] != HubStationTemplate.GIVE_UP:
		problem = "the shipped order is %s" % [template["give_up"]]
	elif shipped.sources_shown == most:
		problem = "the low box gave nothing up"
	elif shipped.compare_shown < 2 and (shipped.numbers_shown > 0 or shipped.sources_shown > 1):
		problem = "the shipped order gave up a comparison first: %d sources, %d numbers, %d comparisons" % [
			shipped.sources_shown, shipped.numbers_shown, shipped.compare_shown]
	elif other.compare_shown == 2:
		problem = "comparisons first kept both comparisons"
	elif other.compare_shown > 0 and (other.sources_shown < most or other.numbers_shown < 2):
		problem = "comparisons first gave up %d sources and %d numbers with %d comparisons left" % [
			most - other.sources_shown, 2 - other.numbers_shown, other.compare_shown]
	shipped.free()
	other.free()
	return problem


func test_the_template_must_name_each_part_once() -> String:
	var text: String = FileAccess.get_file_as_string(HubStationTemplate.DEFAULT_FILE)
	var data: Dictionary = JSON.parse_string(text)
	if HubStationTemplate.parse(text).has("error"):
		return "the shipped template is refused: %s" % HubStationTemplate.parse(text)["error"]
	for bad: Variant in [["sources", "numbers"], ["sources", "numbers", "numbers"], "sources, numbers, compare",
			["sources", "numbers", "names"]]:
		data["give_up"] = bad
		var parsed: Dictionary = HubStationTemplate.parse(JSON.stringify(data))
		if not str(parsed.get("error", "")).contains("give_up"):
			return "give_up %s parsed as %s" % [bad, parsed.get("error", "accepted")]
	return ""
