class_name DevMenuSkin
extends DevMenuEntry

## The dev menu's Skin entry (#1726, SKN-4, SKN-3, ARC-3, decision record
## 0014): each time the menu opens it lists `Skins.available()`, the packs in
## the build and in the headset's storage, so a pack pushed by
## `tools/push_skin.ps1` shows without a restart. Choosing a pack loads
## it away from the main thread (`SkinChoice`, `SkinLoader`, #2784) while its
## row says so and the old look stays; `step` then redresses every registered
## material at once (walls, cockpit, ship, base), whether the menu is still
## open or not, and saves the choice on this device. One of `DevMenuWiring`'s entry helpers
## (`DevMenuEntry`). The list reads no picture, so opening the menu does not
## stop the view (#2783); a pack found to be broken only when it is chosen
## turns into a refused one in the open menu, with its reason. View only: no
## pack or choice reaches the simulation or the profile.

## Saves the choice; tests point it at a temporary file.
var store: SkinChoice = SkinChoice.new()
## The pack refused when it was last chosen, and why; "" for none.
var _refused_id: String = ""
var _refused_reason: String = ""


func _init() -> void:
	super([DevMenuSpec.KIND_SKIN], [SkinChoice.PREFIX])


## A helper with the saved pack already in use; called once when the game starts.
static func started() -> DevMenuSkin:
	var entry: DevMenuSkin = DevMenuSkin.new()
	entry.store.start()
	return entry


## Lists the packs, read now, and shows the one in use on `model`.
func show_on(model: DevMenuModel) -> void:
	_refused_id = ""  # The list itself now says what is known of it.
	model.values.skin.show(Skins.available(), Skins.active_id())
	model.values.skin.loading = store.loading()


## Keeps the "in use" and "loading" notes on their packs, or gives the reason
## on the chosen pack's row when it was refused.
func follow(model: DevMenuModel) -> void:
	model.values.skin.active = Skins.active_id()
	model.values.skin.loading = store.loading()
	if _refused_id != "":
		model.values.skin.refuse(_refused_id, _refused_reason)
		_refused_id = ""


func step() -> void:
	var done: Dictionary = store.step()
	if String(done.get("reason", "")) != "":
		_refused_id = String(done["id"])
		_refused_reason = String(done["reason"])


func choose(result: String) -> void:
	store.choose(result.substr(SkinChoice.PREFIX.length()))
