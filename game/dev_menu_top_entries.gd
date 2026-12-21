class_name DevMenuTopEntries
extends RefCounted

## The helpers behind the dev menu's top list, the entries in no section
## (#1301, #2034): Update (#763; a waiting build is a menu entry, decision
## record 0009, `UpdateWiring`), Check for updates, Test checklist (#1325),
## Remarks (#2831; `DevMenu` opens its page itself, so its helper does nothing) and
## Close. Update and Check for updates lead `DevMenuWiring.entries` and Test checklist and Close end it, around the
## sections' helpers. Split from `DevMenuWiring` so a new top entry adds its
## helper here.

var update: DevMenuUpdate = DevMenuUpdate.new()
var check: DevMenuCheckUpdate = DevMenuCheckUpdate.new()
var checklist: DevMenuChecklist = DevMenuChecklist.new()
## The helpers before the sections' and after them.
var first: Array[DevMenuEntry] = [update, check]
var last: Array[DevMenuEntry] = [checklist, DevMenuEntry.new([DevMenuSpec.KIND_REMARKS], [DevMenuModel.REMARKS]),
	DevMenuEntry.new([DevMenuSpec.KIND_CLOSE], [DevMenuModel.CLOSE], true)]


## Once a frame, first: steps the waiting build's download. `wiring` is
## `DevMenuWiring`'s update wiring (the Update entry chooses through `update`).
func step(wiring: UpdateWiring) -> void:
	if wiring != null:
		wiring.step()


## `tapped`, unless the update takes the tap first (`UpdateWiring.tap_taker`).
func tap_left(tapped: bool, wiring: UpdateWiring) -> bool:
	if tapped and wiring != null and wiring.tap_taker.is_valid() and bool(wiring.tap_taker.call()):
		return false
	return tapped


## Shows the waiting build, if any, on `menu` and on the base's sign (`DevMenuWhere`).
func show_waiting(menu: DevMenu, where: DevMenuWhere, wiring: UpdateWiring) -> void:
	var progress: UpdateProgress = wiring.progress if wiring != null else null
	menu.set_update(wiring.waiting_version() if wiring != null else "",
		wiring != null and wiring.download_busy(), progress)
	where.show_sign(menu.model.update_version, progress, menu.eye())
