class_name DevMenuChecklist
extends DevMenuEntry

## The dev menu's Test checklist entry (#1325, DEV-6): choosing it closes the
## menu and opens the checklist page (`ChecklistWiring.open`). The row shows
## only once a checklist is attached, which a release build never does, so a
## player's menu never offers it. One of `DevMenuWiring`'s entry helpers.

## Opens the page; unset (a release build, or no valid checklist file), the row hides.
var open_page: Callable = Callable()
## True while the page is open (`ChecklistWiring.is_open`); unset, it never is.
var page_open: Callable = Callable()


func _init() -> void:
	super([DevMenuSpec.KIND_CHECKLIST], [DevMenuModel.CHECKLIST], true)


func show_on(model: DevMenuModel) -> void:
	model.checklist_shown = open_page.is_valid()


func choose(_result: String) -> void:
	if open_page.is_valid():
		open_page.call()


## Whether the checklist page takes the controls now (#1538).
func page_shown() -> bool:
	return page_open.is_valid() and bool(page_open.call())
