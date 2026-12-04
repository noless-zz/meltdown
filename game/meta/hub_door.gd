class_name HubDoor
extends RefCounted

## The hangar exit door's three large buttons (#1775, part 8 of #1757; RUN-8,
## CRW-2, RUN-7; the owner: "Launch should be interface on exit of home base,
## like a exit hanger door which has the lunch and resume button and maybe
## first mine selection to start").
##
## Resume, Launch and the first mine, top to bottom, in the order the door
## shows them. Resume is there only while a suspended run waits, and is then
## the main button and the first (#1547: the waiting run is not lost by
## accident). Launch keeps #1547's ask-once wording and actions
## (`HubFitRows.launch_row`): with a run waiting it only asks, and the question
## stands on it until the confirm. The first mine is read only: the run's
## first level has no shaft (`RunState.chosen`), so the button names it and the
## shafts offered under it, from the same shaft file the shaft panel draws
## (`ShaftOffer` labels), and presses nothing.
##
## The buttons' actions are the Launch station's rows' actions, so pressing at
## the door is the Launch station's press and the run starts through the same
## code path. Nothing here changes the model (MP-2).

const RESUME: String = "resume"
const LAUNCH: String = "launch"
const FIRST_MINE: String = "first_mine"
## The stations at the door whose selected row the door's buttons show selected.
const STATIONS: Array[String] = ["launch", "resume"]


## The door's buttons for `model`, top to bottom: {"id", "text", "notes"
## (Array[String], lines under the text), "action" (the row action a press
## performs; {} for none), "main", "selectable", "selected"}. `selected` is the
## action of the row selected at a door station, or {}.
static func buttons(model: HubModel, selected: Dictionary = {}) -> Array[Dictionary]:
	var words: HubWords = model.config.words
	var waiting: Dictionary = model.waiting()
	var out: Array[Dictionary] = []
	if not waiting.is_empty():
		var resume_action: Dictionary = {"action": HubText.ACTION_RESUME}
		out.append(_button(RESUME, words.row("resume_row", waiting), [words.row("resume_note", waiting)],
			resume_action, true, selected))
	var launch: Dictionary = HubFitRows.launch_row(model)
	var asked: Array[String] = []
	if not waiting.is_empty() and model.launch_asking:
		asked = [words.row("launch_ask_row", waiting), words.row("launch_lost_row", waiting)]
	out.append(_button(LAUNCH, str(launch["text"]), asked, launch["action"], waiting.is_empty(), selected))
	out.append(_button(FIRST_MINE, words.row("first_mine_row"), first_mine_notes(model), {}, false, selected))
	return out


## The first mine's line under its button: the shafts offered below it, by
## their short names, or none when the run has no shaft file.
static func first_mine_notes(model: HubModel) -> Array[String]:
	if model.shafts == null or model.shafts.kinds.is_empty():
		return []
	var names: Array[String] = []
	for kind: String in model.shafts.kinds:
		names.append(short_name(str(model.shafts.labels.get(kind, kind))))
	var words: HubWords = model.config.words
	return [words.row("first_mine_note", {"shafts": words.row("list_join").join(names)})]


## A shaft label's name before its colon: "Service lift: quiet, lean pickings"
## gives "Service lift".
static func short_name(label: String) -> String:
	return label.get_slice(":", 0).strip_edges()


## The button marked main: Resume while a run waits, otherwise Launch.
static func main_id(model: HubModel) -> String:
	return RESUME if model.run_waits() else LAUNCH


static func _button(id: String, text: String, notes: Array[String], action: Dictionary, main: bool,
		selected: Dictionary) -> Dictionary:
	return {"id": id, "text": text, "notes": notes, "action": action.duplicate(), "main": main,
		"selectable": not action.is_empty(), "selected": not action.is_empty() and action == selected}
