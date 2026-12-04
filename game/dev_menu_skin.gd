class_name DevMenuSkin
extends DevMenuEntry

## The dev menu's Skin entry (#1726, SKN-4, SKN-3, ARC-3, decision record
## 0014): each time the menu opens it lists `Skins.available()`, the packs in
## the build and in the headset's storage, so a pack pushed by
## `tools/push_skin.ps1` shows without a restart. Choosing a pack calls
## `Skins.apply` through `SkinChoice`, which redresses every registered
## material at once (walls, cockpit, ship, base) while the menu stays open,
## and saves the choice on this device. One of `DevMenuWiring`'s entry helpers
## (`DevMenuEntry`). View only: no pack or choice reaches the simulation or the
## profile.

## Saves the choice; tests point it at a temporary file.
var store: SkinChoice = SkinChoice.new()


func _init() -> void:
	super([DevMenuSpec.KIND_SKIN], [SkinChoice.PREFIX])


## A helper with the saved pack already in use; called once when the game starts.
static func started() -> DevMenuSkin:
	var entry: DevMenuSkin = DevMenuSkin.new()
	entry.store.start()
	return entry


## Lists the packs, read now, and shows the one in use on `model`.
func show_on(model: DevMenuModel) -> void:
	model.values.skin.show(Skins.available(), Skins.active_id())


## Keeps the "in use" note on the pack just chosen.
func follow(model: DevMenuModel) -> void:
	model.values.skin.active = Skins.active_id()


func choose(result: String) -> void:
	store.choose(result.substr(SkinChoice.PREFIX.length()))
