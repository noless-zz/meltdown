extends RefCounted

## The test checklist in a co-op level (#3113, DEV-6, DEV-7, MP-1): a step that flies
## a seed, a level or the tunnel leaves the page open and says in one line that it
## works only when flying alone. A comfort step works as in solo, a station step says
## what it always says away from the base, and in solo every step is as before.

const Menu := preload("res://tests/test_dev_menu_wiring.gd")
const FlyAgain := preload("res://tests/test_coop_menu_fly_again.gd")
const SCRATCH: String = "user://test_checklist_in_coop_"
const TEXT: String = '{"id": "t3", "title": "T", "parts": [{"title": "P", "steps": [' \
	+ '{"id": "seed", "do": "A", "look_for": "a", "action": {"seed": 31}}, ' \
	+ '{"id": "level", "do": "B", "look_for": "b", "action": {"level": "res://data/levels/g2_level.json"}}, ' \
	+ '{"id": "tunnel", "do": "C", "look_for": "c", "action": {"tunnel": true}}, ' \
	+ '{"id": "comfort", "do": "D", "look_for": "d", "action": {"comfort": 3}}, ' \
	+ '{"id": "station", "do": "E", "look_for": "e", "action": {"station": "craft"}}]}]}'
## What the page says of each step in a co-op level; "" for one that is taken.
const COOP_LINES: Dictionary[String, String] = {
	"seed": "Only when flying alone: fly seed #31",
	"level": "Only when flying alone: fly g2_level",
	"tunnel": "Only when flying alone: fly the test tunnel",
	"comfort": "",
	"station": "Only at the home base: open the Workbench station",
}
const CHOICES: Dictionary[String, String] = {
	"seed": "level:seed:31",
	"level": "level:res://data/levels/g2_level.json",
	"tunnel": "level:",
	"comfort": "comfort:3",
}


func test_in_a_co_op_level_a_step_that_flies_says_why_it_does_nothing() -> String:
	var applied: Array[String] = []
	var level_start: LevelStart = LevelStart.new()
	level_start.coop_flown = FlyAgain._host()
	var checklist: ChecklistWiring = _wired(level_start, applied)
	var problem: String = ""
	for id: String in COOP_LINES:
		if problem != "":
			break
		applied.clear()
		_choose(checklist, id)
		var line: String = COOP_LINES[id]
		var want: Array[String] = []
		if line == "":
			want.append(CHOICES[id])
		if applied != want or checklist.is_open() != (line != "") or checklist.is_pinned() != (line == ""):
			problem = "%s applied %s, page open %s, pinned %s" % [id, applied, checklist.is_open(), checklist.is_pinned()]
		elif line != "" and not checklist.page.text().split("\n").has(line):
			problem = "%s: the page shows %s" % [id, checklist.page.text()]
	_done(checklist)
	return problem


func test_the_line_goes_with_the_next_press() -> String:
	var level_start: LevelStart = LevelStart.new()
	level_start.coop_flown = FlyAgain._host()
	var checklist: ChecklistWiring = _wired(level_start, [])
	_choose(checklist, "seed")
	var values: Dictionary = Menu.pad_values()
	values["right_stick"] = Vector2(1.0, 0.0)
	checklist.read(values)
	var text: String = checklist.page.text()
	_done(checklist)
	return "" if not text.contains("Only when flying alone") else "still shown after a press: %s" % text


func test_before_and_after_the_co_op_level_every_step_flies() -> String:
	var applied: Array[String] = []
	var level_start: LevelStart = LevelStart.new()
	var checklist: ChecklistWiring = _wired(level_start, applied)
	var problem: String = ""
	for when: String in ["before", "after"]:
		for id: String in CHOICES:
			applied.clear()
			_choose(checklist, id)
			if problem == "" and (applied != ([CHOICES[id]] as Array[String]) or not checklist.is_pinned()):
				problem = "%s co-op, %s applied %s, pinned %s" % [when, id, applied, checklist.is_pinned()]
		level_start.coop_flown = FlyAgain._host()
		_choose(checklist, "seed")
		level_start.coop_flown = null
	_done(checklist)
	return problem


## Every shipped step's reason stays on one line of the board (criterion 1).
func test_the_shipped_steps_reasons_fit_one_line_of_the_board() -> String:
	var spec: ChecklistBoardSpec = ChecklistBoardSpec.load_file()
	var room: float = (spec.width_m - ChecklistBoardSpec.PAD_M * 2.0) / spec.pixel_size
	for path: String in Checklist.files():
		for step: ChecklistStep in Checklist.load_file(path).steps:
			var words: String = "Only when flying alone: %s" % step.action_text()
			if ChecklistWiring.menu_choice(step).begins_with(DevMenuModel.LEVEL_PREFIX) \
					and words.length() * spec.text_font * DevMenuLook.GLYPH_WIDTH > room:
				return "%s: \"%s\" is wider than the board" % [step.id, words]
	return ""


## Opens the page on step `id` and presses A on its action, as the pilot does.
static func _choose(checklist: ChecklistWiring, id: String) -> void:
	checklist.open()
	checklist.read(Menu.pad_values())  # The opening press let go.
	checklist.model.show_step(checklist.checklist.steps.find(checklist.checklist.step(id)))
	checklist.model.choice = checklist.model.choices().find(ChecklistPageModel.DO)
	checklist.read(Menu.pad_values({"right_button_lower": true}))


static func _wired(level_start: LevelStart, applied: Array[String]) -> ChecklistWiring:
	var checklist: ChecklistWiring = ChecklistWiring.new()
	checklist.available = true
	checklist.store.prefix = SCRATCH
	checklist.apply_choice = func(choice: String) -> void: applied.append(choice)
	var path: String = Menu.scratch("checklist_t3.json")
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(TEXT)
	file.close()
	checklist.attach(null, null, null, level_start, Callable(), "abc123", path)
	return checklist


static func _done(checklist: ChecklistWiring) -> void:
	checklist.page.free()
