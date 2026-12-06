class_name RunCounts
extends RefCounted

## Component counts as a run carries and banks them (#977, CRF-2), split out of
## `RunState` (#1837) to keep that file under 300 lines: checking counts the
## sim hands over, dropping zeros, and an order-free form for hashing.


## Empty when every key is a known kind id of `components` (unchecked when
## null) and every count a whole number of zero or more; otherwise names the
## first bad entry.
static func check(counts: Dictionary, components: ComponentList) -> String:
	var ids: Array = counts.keys()
	ids.sort()
	for id: Variant in ids:
		if typeof(id) != TYPE_STRING or String(id).is_empty():
			return "component id %s must be a non-empty string" % var_to_str(id)
		if components != null and not components.has_kind(id):
			return "unknown component id \"%s\"" % id
		if typeof(counts[id]) != TYPE_INT or int(counts[id]) < 0:
			return "count of \"%s\" must be a whole number of 0 or more" % id
	return ""


static func positive(counts: Dictionary) -> Dictionary[String, int]:
	var kept: Dictionary[String, int] = {}
	for id: Variant in counts:
		if int(counts[id]) > 0:
			kept[String(id)] = int(counts[id])
	return kept


## Insertion order must not change the hash.
static func sorted_pairs(counts: Dictionary[String, int]) -> Array:
	var ids: Array[String] = []
	ids.assign(counts.keys())
	ids.sort()
	var pairs: Array = []
	for id: String in ids:
		pairs.append([id, counts[id]])
	return pairs
