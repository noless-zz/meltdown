class_name CoopSuspendRow
extends RefCounted

## The shaft panel's row that ends a co-op team's evening (#3210, RUN-8, MP-1, CMF-8,
## decision record 0027). The host's panel has it under the shafts, as a solo run has
## "Suspend run"; a joiner's has a line in its place that says the host can keep the run.
##
## The first press only asks, because it ends the evening for everyone, and says so when
## the run kept before will be replaced. The second does it, through `CoopRunSuspend`.
## Highlighting anything else takes the question back. The row is never a vote: it goes
## nowhere near `CoopRun.choose`, so it starts no time and counts for no shaft.
##
## A refused save leaves the panel as it was, with the reason on the row. Once the run is
## kept the panel says so and takes nothing more, until the joiners have left and the host
## goes home too.
##
## Beside `ShaftChoiceWiring`, which hands it the presses, because it joins the flight to
## the `meta/` save. The words are the `coop` block of `data/run/suspend.json` (ARC-4).

const LOG_PREFIX: String = "Meltdown: co-op run"
const BLOCK: String = "coop"
## Matches the shipped file.
const FALLBACK: Dictionary = {
	"row_text": "Suspend the team's run",
	"detail_text": "keep it for another day",
	"ask_text": "Everyone goes home, you keep the run",
	"ask_replace_text": "Everyone goes home, the run kept before is replaced",
	"ask_detail_text": "press again to suspend",
	"leaving_text": "The run is kept",
	"leaving_detail_text": "everyone goes home",
	"refused_text": "Not suspended: the run could not be saved",
	"refused_newer_text": "Not suspended: a newer version kept a run here",
	"refused_detail_text": "you can still choose a shaft",
	"joiner_text": "The host can keep the run for another day",
}

## The flight flown now, set each frame by `LevelChange`; null outside co-op.
var flight: CoopFlight = null
## Tests and the acceptance step point it at a file of their own.
var store: CoopRunSaveStore = CoopRunSaveStore.new()
var words: Dictionary = load_words()

## True once the first press has asked and nothing has taken the question back.
var _asked: bool = false
## True while the row says something other than what it does.
var _changed: bool = false


## The `coop` block of `text` (the words file's when empty), or `FALLBACK` with one
## logged line naming the problem.
static func load_words(text: String = "") -> Dictionary:
	if text == "":
		text = FileAccess.get_file_as_string(RunSuspend.WORDS_FILE)
	var data: Variant = JSON.parse_string(text)
	var block: Variant = (data as Dictionary).get(BLOCK) if data is Dictionary else null
	var problem: String = _check(block)
	if problem != "":
		print("%s: %s: %s; the co-op suspend row uses built-in words" % [LOG_PREFIX, RunSuspend.WORDS_FILE, problem])
		return FALLBACK
	return block


## Puts the row on `model`, the panel that opens for `team`: a joiner gets the line instead.
func open(model: ShaftPanelModel, team: CoopRun) -> void:
	close()
	if team.is_host:
		model.add_row(RunSuspend.ROW_KIND, words["row_text"], words["detail_text"])
	else:
		model.aside = words["joiner_text"]


func close() -> void:
	_asked = false
	_changed = false


## The host pressed the row on `model`: asks, or suspends the run once asked. False when
## the save was refused.
func press(model: ShaftPanelModel) -> bool:
	_changed = true
	if not _asked:
		_asked = true
		_say(model, "ask_replace_text" if store.has_save() else "ask_text", "ask_detail_text")
		return true
	_asked = false
	var problem: String = CoopRunSuspend.suspend(flight, store)
	if problem == "":
		_say(model, "leaving_text", "leaving_detail_text")
		model.settled = true
		return true
	print("%s: not suspended: %s" % [LOG_PREFIX, problem])
	if flight != null and flight.coop_run != null and flight.coop_run.chosen_elsewhere():
		_say(model, "row_text", "detail_text")  # The team's votes were in: the shaft is taken, nothing went wrong.
		return true
	_say(model, "refused_newer_text" if _newer_run_kept() else "refused_text", "refused_detail_text")
	return false


## Once per frame after the pointing: the row says what it does again once anything else
## is highlighted.
func follow(model: ShaftPanelModel) -> void:
	if _changed and not model.settled and model.selected() != RunSuspend.ROW_KIND:
		_asked = false
		_changed = false
		_say(model, "row_text", "detail_text")


## Whether the store refuses because its file is a newer build's, which it never writes over.
func _newer_run_kept() -> bool:
	return store.has_save() and CoopRunSave.parse_json(FileAccess.get_file_as_string(store.path)).too_new


func _say(model: ShaftPanelModel, label: String, detail: String) -> void:
	var row: int = model.kinds.find(RunSuspend.ROW_KIND)
	if row >= 0:
		model.labels[row] = words[label]
		model.details[row] = words[detail]


static func _check(block: Variant) -> String:
	if not block is Dictionary:
		return "\"%s\" must be an object" % BLOCK
	var data: Dictionary = block
	for key: Variant in data:
		if not FALLBACK.has(key):
			return "unknown key %s.%s" % [BLOCK, str(key)]
	for key: String in FALLBACK:
		if not data.get(key) is String or str(data[key]).strip_edges() == "":
			return "%s.%s must be a text that is not empty" % [BLOCK, key]
	return ""
