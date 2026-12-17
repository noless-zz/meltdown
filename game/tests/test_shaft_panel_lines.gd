extends RefCounted

## What each shaft changes, in words (#2566, RUN-1, RUN-6, CRF-7, DEV-7): the
## shaft panel's cards and the hangar door's cards say "more robots (+30%)",
## "alarm rises 50% faster" and "fewer rare components (-70%)", worse amber,
## better green and usual grey. The words and colours are `shaft_panel.json`'s
## `lines`; the numbers are the shaft's own `ShaftOffer` values.

const AlarmTests: GDScript = preload("res://tests/test_alarm.gd")
const RUN_SEED: int = 12345
const PINNED_OFFER: Array[String] = ["crawl", "steady", "deep"]
const PLAIN: Dictionary = {"robot_count": 1.0, "alarm": 1.0}
const EVEN: Array = [1, 1, 1]


static func _lines() -> Dictionary:
	return ShaftPanelLook.load_file()["lines"]


## The texts and tones of one shaft's lines, by source.
static func _by_source(risk: Dictionary, weights: Array) -> Dictionary:
	var found: Dictionary = {}
	for line: Dictionary in ShaftPanelLines.for_shaft(_lines(), risk, weights):
		found[line["source"]] = [line["text"], line["tone"]]
	return found


func test_the_robot_line_reads_more_usual_or_fewer_from_the_offers_numbers() -> String:
	var want: Dictionary = {1.3: ["more robots (+30%)", "worse"], 1.0: ["usual robots", "usual"],
		0.8: ["fewer robots (-20%)", "better"]}
	for count: float in want:
		var got: Array = _by_source({"robot_count": count, "alarm": 1.0}, EVEN)["robots"]
		if got != want[count]:
			return "robot_count %s reads %s, expected %s" % [count, got, want[count]]
	return ""


func test_the_alarm_line_says_how_much_faster_or_slower_it_rises() -> String:
	var want: Dictionary = {1.5: ["alarm rises 50% faster", "worse"], 1.0: ["alarm rises as usual", "usual"],
		0.8: ["alarm rises 20% slower", "better"]}
	for alarm: float in want:
		var got: Array = _by_source({"robot_count": 1.0, "alarm": alarm}, EVEN)["alarm"]
		if got != want[alarm]:
			return "alarm %s reads %s, expected %s" % [alarm, got, want[alarm]]
	return ""


## The alarm line's percent is what the core does with the multiplier:
## `Alarm.step` multiplies every rise by it.
func test_the_alarm_lines_percent_is_the_cores_rise() -> String:
	var plain: Sim = AlarmTests.new()._sim(1.0)
	var risky: Sim = AlarmTests.new()._sim(1.5)
	for tick: int in 120:
		AlarmTests.new()._step(plain, tick % 10 == 0)
		AlarmTests.new()._step(risky, tick % 10 == 0)
	var core: int = roundi((risky.alarm.level / plain.alarm.level - 1.0) * 100.0)
	var said: int = ShaftPanelLines.percent_of("alarm", {"robot_count": 1.0, "alarm": 1.5}, EVEN)
	if plain.alarm.level <= 0.0 or core != said:
		return "the core rises %d%% faster, the line says %d%%" % [core, said]
	return ""


func test_the_finds_line_counts_rare_components_as_the_drops_weigh_them() -> String:
	var want: Dictionary = {[2, 3, 5]: ["more rare components (+50%)", "better"],
		[1, 1, 1]: ["usual rare components", "usual"], [6, 3, 1]: ["fewer rare components (-70%)", "worse"]}
	for weights: Array in want:
		var got: Array = _by_source(PLAIN, weights)["finds"]
		if got != want[weights]:
			return "tier weights %s read %s, expected %s" % [weights, got, want[weights]]
	# The factor is the one `ComponentPickupRules.chance_of` scales a rare drop by.
	var rules: ComponentPickupRules = ComponentPickupRules.new()
	if rules.set_tier_weights([2, 3, 5], {"rare": 3}) != "":
		return "the weights were refused"
	var drop: ComponentDrop = ComponentDrop.new()
	drop.id = "rare"
	drop.chance = 0.1
	if not is_equal_approx(rules.chance_of(drop), 0.1 * ShaftPanelLines.rare_factor([2, 3, 5])):
		return "the drops weigh a rare find %s, the line %s" % [rules.chance_of(drop) / 0.1,
			ShaftPanelLines.rare_factor([2, 3, 5])]
	return ""


func test_every_lines_words_and_colours_come_from_the_file() -> String:
	var text: String = FileAccess.get_file_as_string(ShaftPanelLook.DEFAULT_FILE)
	var edited: String = text.replace("more robots (+{percent}%)", "a crowd, plus {percent} in a hundred") \
		.replace("\"worse_color\": [1.0, 0.7, 0.2]", "\"worse_color\": [0.9, 0.1, 0.1]")
	var look: Dictionary = ShaftPanelLook.parse(edited)
	if look.has("error") or edited == text:
		return "the edited file was refused or unchanged: %s" % look.get("error", "")
	var line: Dictionary = ShaftPanelLines.for_shaft(look["lines"], {"robot_count": 1.3, "alarm": 1.0}, EVEN)[0]
	if line["text"] != "a crowd, plus 30 in a hundred" or line["color"] != Color(0.9, 0.1, 0.1):
		return "the edited file shows %s" % [line]
	var shipped: Dictionary = _lines()
	for tone: String in ["worse", "better", "usual"]:
		if not shipped[tone + "_color"] is Color:
			return "the %s colour is not from the file" % tone
	return ""


func test_no_number_is_written_in_the_words() -> String:
	for row: Dictionary in _lines()["rows"]:
		for key: String in ["more", "fewer", "usual"]:
			var words: String = row[key]
			for i: int in words.length():
				if words.unicode_at(i) >= 48 and words.unicode_at(i) <= 57:
					return "%s.%s holds a number: %s" % [row["source"], key, words]
	var text: String = FileAccess.get_file_as_string(ShaftPanelLook.DEFAULT_FILE)
	var cases: Dictionary[String, String] = {
		text.replace("more robots (+{percent}%)", "more robots (+30%)"): "holds a number",
		text.replace("\"usual robots\"", "\"usual robots, {percent}%\""): "must not contain {percent}",
		text.replace("craft the higher upgrades", "craft tier 3"): "lines.key_text\" holds a number",
		text.replace("\"source\": \"alarm\"", "\"source\": \"robots\""): "lines.rows[1].source",
		text.replace("\"more_is\": \"better\"", "\"more_is\": \"good\""): "lines.rows[2].more_is",
		text.replace("\"usual_color\": [0.62, 0.64, 0.68]", "\"usual_color\": [2, 0, 0]"): "lines.usual_color",
		text.replace("\"font_size\": 23", "\"font_size\": 4"): "lines.font_size",
	}
	for bad: String in cases:
		var parsed: Dictionary = ShaftPanelLook.parse(bad)
		if bad == text or not str(parsed.get("error", "")).contains(cases[bad]):
			return "expected an error saying %s, got %s" % [cases[bad], parsed.get("error", "no error")]
	return ""


func test_the_shipped_file_matches_the_fallback() -> String:
	var shipped: Dictionary = _lines()
	for key: String in ShaftPanelLines.KEYS:
		if str(shipped[key]) != str(ShaftPanelLines.FALLBACK[key]) and key != "font_size":
			return "lines.%s is %s in the file, %s built in" % [key, shipped[key], ShaftPanelLines.FALLBACK[key]]
	if float(shipped["font_size"]) != float(ShaftPanelLines.FALLBACK["font_size"]):
		return "the font sizes differ"
	return ""


func test_the_cards_draw_each_shafts_lines_in_their_colours_and_the_key_under_them() -> String:
	var run: RunWiring = RunWiring.new(RUN_SEED, null, func() -> int: return 77)
	var look: Dictionary = ShaftPanelLook.load_file()
	var shapes: ShaftPanelShapes = ShaftPanelShapes.load_file()
	var model: ShaftPanelModel = ShaftPanelModel.build(PINNED_OFFER, run.shafts, look, shapes)
	var panel: ShaftPanel = ShaftPanel.new(look, shapes)
	panel.show_model(model, true)
	var cards: Array[ShaftPanelCard] = panel.cards()
	var problem: String = ""
	if cards.size() != PINNED_OFFER.size():
		problem = "%d cards" % cards.size()
	for i: int in cards.size():
		if problem != "":
			break
		var want: Array[Dictionary] = ShaftPanelLines.for_shaft(look["lines"], run.shafts.risks[PINNED_OFFER[i]],
			run.shafts.rewards[PINNED_OFFER[i]])
		var shown: Array[Array] = cards[i].lines_shown()
		if shown.size() != want.size():
			problem = "%s shows %d lines" % [PINNED_OFFER[i], shown.size()]
		for j: int in mini(shown.size(), want.size()):
			if shown[j] != [want[j]["text"], want[j]["color"], want[j]["color"]]:
				problem = "%s line %d shows %s, expected %s" % [PINNED_OFFER[i], j, shown[j], want[j]]
	# deep: robots x1.3 is worse, amber; steady: alarm x1.0 is usual, grey.
	if problem == "" and (cards[2].lines_shown()[0][1] != look["lines"]["worse_color"]
			or cards[1].lines_shown()[1][1] != look["lines"]["usual_color"]):
		problem = "the tones are coloured %s and %s" % [cards[2].lines_shown()[0], cards[1].lines_shown()[1]]
	if problem == "" and panel.key_text() != "Rare components craft the higher upgrades.":
		problem = "the key reads \"%s\"" % panel.key_text()
	panel.free()
	return problem
