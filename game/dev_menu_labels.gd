class_name DevMenuLabels
extends DevMenuEntry

## The dev menu's Controller labels entry (#1852, PLT-5, CMF-4): Auto (the
## labels fade while the hand is out of view), Always shown or Hidden. The
## menu opens on the mode in force, a first launch's Always shown included,
## and choosing a mode saves it and shows it at once, while the menu stays
## open. The menu opens with the left menu button, which needs no label to
## find. One of `DevMenuWiring`'s entry helpers (`DevMenuEntry`). View only:
## the mode reaches the labels' opacity and nothing else (ARC-3, CMF-6).

## The rig whose labels the entry sets (`xr_rig.gd`); null in tests without one.
var rig: Node = null


func _init() -> void:
	super([DevMenuSpec.KIND_LABELS], [LabelSetting.PREFIX])


## Shows the mode in force on `model`.
func show_on(model: DevMenuModel) -> void:
	var visibility: LabelVisibility = _visibility()
	model.values.labels.select(visibility.mode() if visibility != null else LabelSetting.AUTO)


func choose(result: String) -> void:
	if rig != null and rig.has_method("choose_labels"):
		rig.call("choose_labels", result.substr(LabelSetting.PREFIX.length()))


func _visibility() -> LabelVisibility:
	return rig.get("labels") as LabelVisibility if rig != null else null
