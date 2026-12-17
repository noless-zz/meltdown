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
## stands on it until the confirm.
##
## The first mine (#1920) is the Launch station's row under Launch
## (`pick_row`): each press steps the pick (`HubFirstMine`) through the three
## shafts the run offers for its first level. The button names the shaft shown,
## its label under it, and carries the shaft's `kind`, `risk` and `reward` from
## the shaft file, so the door panel words them as the between-level shaft
## panel does. With nothing picked it lists the three; once Launch is pressed
## it names the shaft the seed took. With no offer (no run ready at its first
## level) it is read only and names every shaft in the file, as before.
##
## Under the first mine's button, while the pilot can pick (#2546; the owner:
## "a door should have like a screen ... which you can select, one of the
## three doors or maybe press random"), its `cards`: the three offered shafts
## side by side, each with its label and its risk and reward, then "Random".
## A card's action flies that shaft at once (`ACTION_FLY`); Random's flies the
## one the run's seed takes, the same for the same seed. The Launch station has
## a row for each card under the first mine (`card_rows`), so the stick and A,
## or the aim on a card, select and press the same action.
##
## The buttons' actions are the Launch station's rows' actions, so pressing at
## the door is the Launch station's press and the run starts through the same
## code path. Nothing here changes the model (MP-2).

const RESUME: String = "resume"
const LAUNCH: String = "launch"
const FIRST_MINE: String = "first_mine"
## A door card's press (#2546): {"action": ACTION_FLY, "shaft": kind}, "" for Random.
const ACTION_FLY: String = "first_mine_fly"
## Random's card id; a shaft's card is `card_id(index)`.
const RANDOM: String = "random"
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
	out.append(first_mine_button(model, selected))
	return out


## The first mine's button: the pick's row and notes, and the shown shaft's
## `kind`, `risk` and `reward` ("" and {} for none); read only with no offer.
static func first_mine_button(model: HubModel, selected: Dictionary) -> Dictionary:
	var mine: HubFirstMine = model.first_mine
	if not mine.can_pick():
		return _button(FIRST_MINE, model.config.words.row("first_mine_row"), first_mine_notes(model), {}, false, selected)
	var row: Dictionary = pick_row(model)
	var made: Dictionary = _button(FIRST_MINE, str(row["text"]), _pick_notes(model), row["action"], false, selected)
	var kind: String = mine.shown()
	made["kind"] = kind
	made["risk"] = model.shafts.risks.get(kind, {}) if model.shafts != null else {}
	made["reward"] = model.shafts.rewards.get(kind, []) if model.shafts != null else []
	made["cards"] = cards(model, selected)
	return made


## The first mine's cards (#2546): one per offered shaft in offer order,
## {"id", "kind", "text" (its short name), "notes" ([the label after its
## short name], so title and note read the whole label), "risk",
## "reward", "action", "selected", "picked", "label"}, then Random's, with "kind" "",
## no risk and the seed's line under it. [] while nothing can be picked.
static func cards(model: HubModel, selected: Dictionary = {}) -> Array[Dictionary]:
	var mine: HubFirstMine = model.first_mine
	var out: Array[Dictionary] = []
	if not mine.can_pick():
		return out
	var words: HubWords = model.config.words
	for i: int in mine.offer.size():
		var kind: String = mine.offer[i]
		var label: String = _label(model, kind)
		var card: Dictionary = _button(card_id(i), short_name(label), [label_tail(label)], fly_action(kind), false,
			selected)
		card["kind"] = kind
		card["label"] = label
		card["risk"] = model.shafts.risks.get(kind, {}) if model.shafts != null else {}
		card["reward"] = model.shafts.rewards.get(kind, []) if model.shafts != null else []
		card["picked"] = mine.shown() == kind
		out.append(card)
	var random: Dictionary = _button(RANDOM, words.row("first_mine_random_row"), [words.row("first_mine_random_note")],
		fly_action(""), false, selected)
	random["kind"] = ""
	random["label"] = random["notes"][0]
	random["picked"] = false
	out.append(random)
	return out


## The Launch station's rows for the cards (#2546), under the first mine: "Fly
## Long drop" per offered shaft with its label as the note, then Random. [] with no offer.
static func card_rows(model: HubModel) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for card: Dictionary in cards(model):
		var text: String = model.config.words.row("first_mine_fly_row", {"shaft": card["text"]}) \
			if card["kind"] != "" else str(card["text"])
		out.append(HubRows.noted(HubRows.acting(text, card["action"]), str(card["label"])))
	return out


## The shaft a card's press flies with `action` ({"action": ACTION_FLY,
## "shaft"}): the card's shaft, or for Random the one the run's seed takes.
static func flown_by(model: HubModel, action: Dictionary) -> String:
	var kind: String = str(action.get("shaft", ""))
	return kind if kind != "" else model.first_mine.seeded


static func fly_action(kind: String) -> Dictionary:
	return {"action": ACTION_FLY, "shaft": kind}


static func card_id(index: int) -> String:
	return "shaft_%d" % index


## The Launch station's first-mine row (#1920): "First mine: Long drop" for the
## shaft shown, or not picked; pressing it steps the pick. {} with no offer.
static func pick_row(model: HubModel) -> Dictionary:
	var mine: HubFirstMine = model.first_mine
	if not mine.can_pick():
		return {}
	var words: HubWords = model.config.words
	var kind: String = mine.shown()
	var text: String = words.row("first_mine_none_row") if kind == "" else \
		words.row("first_mine_pick_row", {"shaft": short_name(_label(model, kind))})
	var note: String = _label(model, kind) if kind != "" else _pick_notes(model)[0]
	return HubRows.noted(HubRows.acting(text, {"action": HubFirstMine.ACTION}), note)


## Under the first mine while picking: the shown shaft's label (and, revealed,
## that the seed picked it), or the three offered by their short names.
static func _pick_notes(model: HubModel) -> Array[String]:
	var mine: HubFirstMine = model.first_mine
	var words: HubWords = model.config.words
	var kind: String = mine.shown()
	if kind == "":
		var names: Array[String] = []
		for each: String in mine.offer:
			names.append(short_name(_label(model, each)))
		return [words.row("first_mine_offer_note", {"shafts": words.row("list_join").join(names)})]
	if mine.pick == "":
		return [_label(model, kind), words.row("first_mine_seeded_note")]
	return [_label(model, kind)]


static func _label(model: HubModel, kind: String) -> String:
	return str(model.shafts.labels.get(kind, kind)) if model.shafts != null else kind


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


## A shaft label's words after its short name: "Service lift: quiet, lean
## pickings" gives "quiet, lean pickings"; "" for a label without a colon.
static func label_tail(label: String) -> String:
	return label.substr(label.find(":") + 1).strip_edges() if label.contains(":") else ""


## The button marked main: Resume while a run waits, otherwise Launch.
static func main_id(model: HubModel) -> String:
	return RESUME if model.run_waits() else LAUNCH


static func _button(id: String, text: String, notes: Array[String], action: Dictionary, main: bool,
		selected: Dictionary) -> Dictionary:
	return {"id": id, "text": text, "notes": notes, "action": action.duplicate(), "main": main,
		"selectable": not action.is_empty(), "selected": not action.is_empty() and action == selected}
