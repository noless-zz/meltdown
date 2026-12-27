class_name DevMenuActs
extends RefCounted

## What one pressed action does to a `DevMenuModel` (#753, #1301), split out
## so the model stays under about 300 lines as entries are added (#1726). The
## model keeps its fields, its rows and the held-button bookkeeping; this file
## only steps, opens sections and confirms. Nothing here reads or writes the
## simulation (MP-2, ARC-3).


## Acts on `action`, pressed this frame; returns what was confirmed, or "".
static func act(model: DevMenuModel, action: String) -> String:
	match action:
		DevMenuModel.UP, DevMenuModel.DOWN:
			model.rows.step(-1 if action == DevMenuModel.UP else 1)
			model.return_armed = false  # Moving to another row cancels the confirm step.
		DevMenuModel.LEFT, DevMenuModel.RIGHT:
			var helper: DevMenuValue = model.value(model.kind())
			if helper != null:
				helper.step(-1 if action == DevMenuModel.LEFT else 1)
		DevMenuModel.CONFIRM:
			return confirm(model)
		_:
			if model.kind() == DevMenuSpec.KIND_LEVEL and model.levels.choice() == DevMenuLevels.CHOICE_SEED:
				model.levels.step_seed(DevMenuModel.SEED_STEPS[action])
	return ""


## Confirms the highlighted row: opens a section, goes back, or returns the
## entry's result. A value entry whose helper gives "" (a refused skin pack,
## #1726) confirms nothing.
static func confirm(model: DevMenuModel) -> String:
	var kind: String = model.kind()
	if kind == DevMenuModel.KIND_SECTION:
		model.rows.open_section(DevMenuRows.section_of(model.selected))
		return ""
	if kind == DevMenuModel.KIND_BACK:
		model.rows.back()
		return ""
	var helper: DevMenuValue = model.value(kind)
	if helper != null:
		return helper.confirmed()
	if kind == DevMenuSpec.KIND_RETURN:
		model.return_armed = not model.return_armed
		return "" if model.return_armed else DevMenuModel.RETURN
	if DevMenuSpecTeam.ship_of(kind) >= 0:
		return DevMenuModel.MUTE_PREFIX + str(DevMenuSpecTeam.ship_of(kind))
	return str(DevMenuModel.ACTION_RESULTS.get(kind, DevMenuModel.CLOSE))
