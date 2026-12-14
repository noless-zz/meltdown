class_name DevMenuDisplayEntries
extends RefCounted

## The helpers behind the dev menu's Display section (#1301, #2034): Map place
## and Map turn (#1321), Render scale (#1417, read-only) and Skin (#1726,
## SKN-4: the pack list comes from `DevMenuSkin`) and the rock soften test
## (#2274, `DevMenuRockSoften`). Split from `DevMenuWiring`
## so a new display entry adds its helper here.

## This section's helpers, in the order `DevMenuWiring` lists them.
var entries: Array[DevMenuEntry] = [DevMenuMap.new(), DevMenuSkin.started(), DevMenuRenderScale.new(),
	DevMenuRockSoften.new()]
