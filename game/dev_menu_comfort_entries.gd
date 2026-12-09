class_name DevMenuComfortEntries
extends RefCounted

## The helpers behind the dev menu's Comfort section (#1301, #2034): Comfort,
## Break reminder, Refresh, Swivel chair, Auto-level, the speed-change
## vignette and strength, and Foveation. Split from `DevMenuWiring` so a new
## comfort entry adds its helper here. Comfort comes first: Refresh, Swivel
## chair, Auto-level and the vignette follow a Comfort choice (CMF-4, ARC-3).

## The Comfort entry; shows the active preset, the custom mode included.
var comfort: DevMenuComfort = null
## The Break reminder entry; opens on the reminder's own state.
var break_entry: DevMenuBreak = null
## The Refresh entry's 120 Hz option; null without a refresh rate.
var refresh: DevMenuRefresh = null
## The Swivel chair entry; applies the saved choice to the comfort wiring when made.
var swivel: DevMenuSwivel = null
var foveation: DevMenuFoveation = null
## This section's helpers, in the order `DevMenuWiring` lists them.
var entries: Array[DevMenuEntry] = []


func _init(p_comfort: ComfortWiring, p_break_prompt: BreakPromptWiring, p_rate: RefreshRate,
		p_foveation: FoveationSwitch) -> void:
	refresh = DevMenuRefresh.new(p_rate, p_comfort) if p_rate != null else null
	comfort = DevMenuComfort.new(p_comfort)
	break_entry = DevMenuBreak.new(p_break_prompt)
	swivel = DevMenuSwivel.new(p_comfort)
	swivel.start()
	var no_refresh: DevMenuEntry = DevMenuEntry.new([DevMenuSpec.KIND_REFRESH], [DevMenuModel.REFRESH_PREFIX])
	var auto_level: DevMenuAutoLevel = DevMenuAutoLevel.started(p_comfort)
	foveation = DevMenuFoveation.new(p_foveation)
	entries = [comfort, break_entry, refresh if refresh != null else no_refresh, swivel, auto_level,
		foveation, DevMenuAccelVignette.new(p_comfort)]
