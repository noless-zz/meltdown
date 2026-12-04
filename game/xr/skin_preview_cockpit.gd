class_name SkinPreviewCockpit
extends Node

## Builds the cockpit for the skin preview scene (#1815, SKN-5): the frame of
## a comfort preset's cockpit, exactly as the game builds it (`CockpitFrame`,
## its surfaces dressed in the skin pack in use, #1648). It lives in `xr/`
## because the cockpit does, and `view/skin_preview.gd` may not depend on
## `xr/`; the preview scene file puts this node beside it and the preview
## takes `build` as its stage's cockpit builder. It builds no comfort state
## and changes no setting (ARC-3): the preset is only read for its cockpit file.


## The cockpit frame of comfort preset `preset` (1..4), its origin the eye.
## A rejected cockpit file still gives a frame from the spec's defaults, as
## in the game.
func build(preset: int) -> Node3D:
	var spec: CockpitSpec = CockpitSpec.for_preset(ComfortPresetFiles.load_number(preset))
	if spec.error != "":
		push_warning("skin preview: cockpit for preset %d rejected, using defaults: %s" % [preset, spec.error])
	return CockpitFrame.new(spec)
