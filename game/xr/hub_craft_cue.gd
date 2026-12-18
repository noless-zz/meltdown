class_name HubCraftCue
extends RefCounted

## When the Workbench tree's crafting moment starts and what flies in it
## (#1402, #1568, CRF-3), split from `HubTreeView` to keep that file short
## (#1818). A node drawn buildable before and built now is the craft; nodes
## that went from locked to buildable with it are the ones it unlocked; the
## component icons beside the rows shown before are what it spent. It reads
## the drawing's states only and writes no simulation state (MP-2).
##
## `make` builds an icon: `make.call(icon: Dictionary, size: float) -> HubIcon`.


## Starts `moment` when a node in `before` (id to state) shown buildable is
## built in `states` now. `spent` is `component_icons` of the rows before.
static func start(moment: HubCraftMoment, before: Dictionary[String, String], states: Dictionary[String, String],
		spent: Array[Dictionary], size: float, layers: int, make: Callable) -> void:
	var built: String = ""
	var opened: Array[String] = []
	for id: String in states:
		if before.get(id, "") == HubTreeView.READY and states[id] == HubTreeView.BUILT:
			built = id
		elif before.get(id, "") == HubTreeView.LOCKED and states[id] == HubTreeView.READY:
			opened.append(id)
	if built == "":
		return
	var flying: Array[Dictionary] = []
	var used: Dictionary[String, int] = {}
	for each: Dictionary in spent:  # The moment stands where the nodes do.
		var key: String = _key(each["icon"], each["size"])
		var icon: HubIcon = moment.flying_icon(key, used.get(key, 0), make.bind(each["icon"], each["size"]))
		used[key] = used.get(key, 0) + 1
		flying.append({"icon": icon, "at": each["at"] - moment.position})
	moment.start(built, opened, flying, size, layers)


## Has `moment` hold a flying icon for each component icon among `row_icons`,
## so a craft from this selection flies icons made before it (#1568).
static func reserve(moment: HubCraftMoment, row_icons: Array[HubIcon], make: Callable) -> void:
	var wanted: Dictionary[String, int] = {}
	for each: Dictionary in component_icons(row_icons):
		var key: String = _key(each["icon"], each["size"])
		wanted[key] = wanted.get(key, 0) + 1
		moment.flying_icon(key, wanted[key] - 1, make.bind(each["icon"], each["size"]))


## The component icons among `row_icons`, where they are: what a craft from
## the rows they stand beside spends.
static func component_icons(row_icons: Array[HubIcon]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for drawn: HubIcon in row_icons:
		var icon: Dictionary = drawn.get_meta(&"icon", {})
		if str(icon.get("group", "")) == "component":
			out.append({"icon": icon, "at": drawn.position, "size": drawn.size_m})
	return out


static func _key(icon: Dictionary, size: float) -> String:
	return "fly|%s|%s|%s" % [icon.get("group", ""), icon.get("id", ""), size]
