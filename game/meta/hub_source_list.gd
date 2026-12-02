class_name HubSourceList
extends RefCounted

## Where a component the pilot is short of comes from, as the Workbench's card
## draws it (#1559, CRF-1, CRF-3, CRF-7, CRW-2): each source's icon and a short
## caption ("Hauler, lv 2+"), shallowest first. The answer is
## `ComponentSources`' (#1540), which reads the robot files, the generator's
## first levels and the reactor's grant; nothing here names a robot or a kind
## (ARC-4), and no source is written by hand. A kind no source gives yields
## the one "No source" entry, so a data gap shows at the base too.
##
## Pure: it reads only what it is given, and the Workbench only draws it.

## The icon group the sources are drawn from; a robot's icon is its type id,
## the reactor's `REACTOR_ICON`.
const ICON_GROUP: String = "source"
const REACTOR_ICON: String = "reactor"


## The sources of component `id` in `sources`, worded by `words`: each
## {"icon": {"group", "id"}, "caption", "missing": false}; for a kind with no
## source, one {"icon": {}, "caption": the "no source" words, "missing": true}.
static func of(sources: ComponentSources, words: HubWords, id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for source: ComponentSource in sources.of(id):
		out.append({"icon": icon(source), "caption": words.row("card_source", {"name": name(source, words),
			"level": source.first_level}), "missing": false})
	if out.is_empty():
		out.append({"icon": {}, "caption": words.row("card_no_source"), "missing": true})
	return out


## The icon `source` is drawn as: its robot type's, or the reactor's.
static func icon(source: ComponentSource) -> Dictionary:
	var id: String = REACTOR_ICON if source.kind == ComponentSource.REACTOR else source.robot_id
	return {"group": ICON_GROUP, "id": id}


## The name `source` is called by: the robot's shown name (its id when its
## file gives none), or the reactor's word.
static func name(source: ComponentSource, words: HubWords) -> String:
	if source.kind == ComponentSource.REACTOR:
		return words.row("card_reactor")
	return source.robot_name if source.robot_name != "" else source.robot_id
