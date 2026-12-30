class_name HubTextDrawing
extends HubTextState

## What a station draws besides its words, what pointing at that drawing
## selects, and the Workbench's faces and page flips (CRW-2, #1771, #1773,
## #1775, #1776). Split from `HubText`, which extends it, to keep that file
## under the size limit (#2444, DEV-1). None of these calls a method only
## `HubText` has; the helpers they hand `self` to take a `HubText`, and only a
## `HubText` is ever made, so callers still reach each one on the hub text.


## What the sign over station `id` says instead of its name (`HubOutside`, #3294), or "".
func sign_words(id: String) -> String:
	return HubOutside.sign_words(self, id)


## Whether the stick flips pages here and only the aim selects (#1771): the
## Workbench's tree and Locker (`HubBenchPages`).
func flips_pages() -> bool:
	return shows_tree() or shows_locker()


## Flips `delta` Workbench pages (`HubBenchPages.flip`); false before the first.
func flip(delta: int) -> bool:
	return HubBenchPages.flip(self, delta)


## Index of the Workbench page shown (`HubBenchPages`); -1 where the stick does not flip pages.
func page_shown() -> int:
	return HubBenchPages.shown(self) if flips_pages() else -1


## Shows Workbench face `p_face` with node or Locker item `id` selected (else
## the first row), the tree's window on `window` (`HubCraftTree.drawing`) or following it.
func show_on(p_face: String, id: String, window: Variant = null) -> void:
	HubTextChoose.show_face(self, p_face, id, window)


## Pointing at Locker item `id` (a tile) selects its row (`HubTextAim.point_item`).
func point_item(id: String) -> String:
	return HubTextAim.point_item(self, id)


## Stick left with a bay slot chosen: back to the ship, on that slot; false otherwise.
func back() -> bool:
	return HubTextChoose.back(self)


## The tree node at `at`, or "" (`HubTextAim.slot_at`).
func slot_at(at: Vector2) -> String:
	return HubTextAim.slot_at(self, at)


## Pointing at `at` selects the node there (`HubTextAim.point_slot`).
func point_slot(at: Vector2) -> String:
	return HubTextAim.point_slot(self, at)


## What the station in use draws besides its words (`HubTextAim.drawing`), or {}.
func drawing() -> Dictionary:
	return HubTextAim.drawing(self)


## The fitting slots as mounts on the ship in the room (`HubFitMounts`, #1776).
func ship_mounts() -> Dictionary:
	return HubFitMounts.drawing(self)


## Pointing at the mount of `slot` selects its row at the bay (`HubFitMounts.point`).
func point_mount(slot: String) -> String:
	return HubFitMounts.point(self, slot)


## What fits the slot chosen, floating round its pin (`HubFitOptions`, #3039).
func fit_options() -> Dictionary:
	return HubFitOptions.drawing(self)


## Pointing at floating choice `key` selects its row (`HubFitOptions.point`).
func point_option(key: String) -> String:
	return HubFitOptions.point(self, key)


## The Logbook's billboard on the base's wall (`HubLogFigures.billboard`,
## #1773): drawn whatever station is in use, so it needs none chosen.
func log_board() -> Dictionary:
	return HubLogFigures.billboard(model)


## What station `id` shows while it is not in use (`HubBoard.at_rest`, #3065), or {}.
func rest_drawing(id: String) -> Dictionary:
	return HubBoard.at_rest(model, id)


## Chooses bay slot `chosen` ("" for none) and selects slot `slot`'s row, or the first.
func select_slot(chosen: String, slot: String) -> void:
	HubTextChoose.select_slot(self, chosen, slot)


## Whether the Workbench shows its tree (or its Parts Locker) now.
func shows_tree() -> bool:
	return face == HubLocker.TREE and HubCraftTree.shows(model, station)


func shows_locker() -> bool:
	return face == HubLocker.LOCKER and HubLocker.shows(model, station)
