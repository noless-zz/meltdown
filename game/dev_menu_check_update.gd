class_name DevMenuCheckUpdate
extends DevMenuEntry

## The dev menu's Check for updates entry (DEV-8, PLT-1): asks for a newer
## build now, the same request the game sends at start, and shows the answer
## after the row's label while the menu stays open: up to date, or why the
## check failed. Once a build waits, the Update entry takes this row's place,
## so the top list keeps to `max_rows_visible` rows (#1301). The
## start-up check's answer shows there too, so a check that failed silently at
## start can be read without asking again. Shows only in a build that may
## check. It reads the update wiring and writes no simulation state (MP-2).

## The update wiring; null in tests without one.
var update: UpdateWiring = null


func _init() -> void:
	super([DevMenuSpec.KIND_CHECK_UPDATE], [DevMenuModel.CHECK_UPDATE])


func show_on(model: DevMenuModel) -> void:
	model.check_shown = update != null and update.may_check()
	follow(model)


func follow(model: DevMenuModel) -> void:
	model.check_words = update.check_words() if update != null else ""


func choose(_result: String) -> void:
	if update != null:
		update.check_now()
