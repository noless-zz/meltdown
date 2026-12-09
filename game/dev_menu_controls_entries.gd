class_name DevMenuControlsEntries
extends RefCounted

## The helpers behind the dev menu's Controls section (#1301, #2034): Controls,
## Hands and Pitch (`DevMenuControls`) and Controller labels (#1852). Split
## from `DevMenuWiring` so a new controls entry adds its helper here.

## The Controls, Hands and Pitch entries, with the stores `main.gd` reads.
var controls: DevMenuControls = null
var labels: DevMenuLabels = DevMenuLabels.new()
## This section's helpers, in the order `DevMenuWiring` lists them.
var entries: Array[DevMenuEntry] = []


func _init(p_scheme: ControlSchemeSwitch, p_mapping: ThumbstickMapping) -> void:
	controls = DevMenuControls.new(p_scheme, p_mapping)
	entries = [controls, labels]


## The labels' setting shows on `rig`'s controllers (#1852).
func attach(rig: Node3D) -> void:
	labels.rig = rig
