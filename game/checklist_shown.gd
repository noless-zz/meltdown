class_name ChecklistShown
extends RefCounted

## The test checklist shown and the marks on its steps (#1325, #2389, DEV-6):
## the checklist file loaded, its session and page model, the marks saved
## before taken back, and each new mark saved at once with the build commit,
## the time, the comfort preset and the level or seed flying. No page and no
## input: those are `ChecklistWiring`'s.
##
## Split out of `ChecklistWiring` as its base class (#3109), as `DevMenuText`
## is of `DevMenu`, so the wiring stays under the size limit; being a base
## class, all of it is still reached through the wiring, so no caller changed.
## It sits beside the wiring because a mark reads the comfort preset and the
## level source. Nothing here writes simulation state (MP-2).

const LOG_PREFIX: String = "Meltdown: checklist"

var checklist: Checklist = null
var session: ChecklistSession = null
var model: ChecklistPageModel = null
## The board's rows and buttons over `model` (#2228); remade when `model` is swapped.
var board: ChecklistBoardModel = null:
	get:
		if model != null and (board == null or board.page != model):
			board = ChecklistBoardModel.new(model)
		return board
var store: ChecklistStore = ChecklistStore.new()
## The build's commit, written with every result.
var commit: String = BuildInfo.UNKNOWN
## Why the last save failed, or "".
var save_error: String = ""
## The checklist files the switch goes through (#2389), and the one shown.
var paths: Array[String] = []
var path_shown: String = ""

var _comfort: ComfortWiring = null
var _level_start: LevelStart = null


## The checklist a build shows: the last file in name order under `Checklist.DIR`, or "".
static func default_path() -> String:
	var found: Array[String] = Checklist.files()
	return found[-1] if not found.is_empty() else ""


## Shows `read` (loaded from `file`) with its saved marks taken back.
func _use(read: Checklist, file: String) -> void:
	checklist = read
	path_shown = file
	session = ChecklistSession.new(checklist)
	var restored: int = store.load_into(session)
	print("%s %s: %d steps, %d already marked" % [LOG_PREFIX, checklist.id, checklist.steps.size(), restored])
	model = ChecklistPageModel.new(session)


## Marks the step shown with `p_mark` and the page's remark, saves the
## results and shows the next step. Returns why it was refused, or "".
func mark(p_mark: String) -> String:
	var problem: String = session.mark(model.step, p_mark, model.remark, context(),
		Time.get_datetime_string_from_system(true) + "Z")
	if problem == "":
		var step_id: String = checklist.steps[model.step].id
		save_error = store.save(session, commit)
		print("%s %s %s%s" % [LOG_PREFIX, step_id, p_mark, "; not saved: " + save_error if save_error != "" else ""])
		model.show_step(session.current)
	return problem


## What the game is doing now, saved with a mark: the comfort preset and the
## level source (a seed as `seed:<n>`, a level file, or "" for the tunnel).
func context() -> Dictionary:
	return {
		"preset": _comfort.number if _comfort != null else 0,
		"source": _level_start.source if _level_start != null else "",
	}
