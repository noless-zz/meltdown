class_name SkinPreviewCaption
extends RefCounted

## The words over the skin preview (`SkinPreview`, SKN-5, SKN-6): the caption
## naming the pack, view and lighting shown, and the dark box the checks panel
## sits in. Kept apart from `SkinPreview` (#2254) so that scene stays about
## opening packs and stepping views, under the line limit, while the text
## shown beside each view can grow on its own. Presentation only (ARC-3).


## The caption for `preview` showing view number `index` of its views.
static func text(preview: SkinPreview, index: int) -> String:
	var lines: PackedStringArray = []
	var root: String = preview.asked_root
	var skin: String = preview.asked_skin
	lines.append("Skin %s%s" % [Skins.active_id(), "" if root == "" else " from %s" % root])
	lines.append("Showing default, toggled from candidate %s" % skin if preview.showing_default
			else "Showing candidate %s" % skin)
	if preview.refusal != "":
		lines.append("Refused %s: %s. Showing default." % [skin, preview.refusal])
	if preview.views_error != "":
		lines.append("No views: %s" % preview.views_error)
	else:
		var stage: SkinPreviewStage = preview.stage()
		var list: Array[Dictionary] = preview.views()
		var view: Dictionary = list[index]
		lines.append("View %d/%d: %s (%s), %s lighting" % [index + 1, list.size(), view["id"],
				", ".join(PackedStringArray(view["targets"])), stage.lighting])
		if (view["lightings"] as Array).size() < SkinPreviewViews.LIGHTINGS.size():
			lines.append("The game draws no emergency light here.")
		if stage.problem != "":
			lines.append("Not drawn: %s" % stage.problem)
	lines.append("Right / Left: next / previous view.  E: normal / emergency lighting.")
	lines.append("T: candidate / default.  P: show / hide the checks panel.")
	if skin == SkinTestImage.ID:
		lines.append("Test image: a red arrow up on the left, a blue F on the right, when it lies right.")
	return "\n".join(lines)


## A dark panel in the view's top right corner, so its text reads over a bright
## tunnel. Added under `viewport` in a `Checks` layer, so an acceptance
## screenshot of the view holds it; its `Text` label carries the rows.
static func build_panel(viewport: SubViewport) -> PanelContainer:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "Checks"
	viewport.add_child(layer)
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "Panel"
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.7)
	style.set_content_margin_all(10.0)
	panel.add_theme_stylebox_override("panel", style)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	layer.add_child(panel)
	var text_label: Label = Label.new()
	text_label.name = "Text"
	panel.add_child(text_label)
	return panel
