class_name HubRowOwners
extends RefCounted

## Which rows of a hub text's set own which detail rows (#1300, #1357), worked
## out once for the set (#2509, PRF-2, CRW-2). A stick step lists the same set
## again with another row selected; finding the owner and asking every row's
## dictionary whose detail it is, for the Workbench's near 190 rows, was about
## a tenth of a millisecond a step. Read only (MP-2).

## A row that is no detail, and a selected row that owns none.
const NOT_A_DETAIL: int = -1
const OWNS_NONE: int = -2

var _rows: Array[Dictionary]
## Each row's owner as an index into the owners' names, or `NOT_A_DETAIL`.
var _detail_of: PackedInt32Array = PackedInt32Array()
## By selectable row, the index of the name its details give, or `OWNS_NONE`.
var _owned_by: PackedInt32Array = PackedInt32Array()
## The same with no row selected.
var _none: int = OWNS_NONE


func _init(rows: Array[Dictionary]) -> void:
	_rows = rows
	var names: Dictionary[String, int] = {}
	for entry: Dictionary in rows:
		if not entry.has("detail_of"):
			_detail_of.append(NOT_A_DETAIL)
			continue
		var owner: String = str(entry["detail_of"])
		if not names.has(owner):
			names[owner] = names.size()
		_detail_of.append(names[owner])
	_none = names.get("", OWNS_NONE)
	for entry: Dictionary in rows:
		if entry["selectable"]:
			_owned_by.append(names.get(str(entry.get("owns", (entry["action"] as Dictionary).get("id", ""))), OWNS_NONE))


## Whether this was worked out for `rows`, the very array.
func of(rows: Array[Dictionary]) -> bool:
	return is_same(_rows, rows)


## Takes `rows` in place of the rows this was worked out for: the same nodes
## and details in the same order, some read afresh after a build (#2585).
func renewed(rows: Array[Dictionary]) -> void:
	_rows = rows


## The rows with selectable row `row` selected: every row that is no detail,
## and that row's details.
func listed(row: int) -> Array[Dictionary]:
	var owner: int = _owned_by[row] if row >= 0 and row < _owned_by.size() else _none
	var out: Array[Dictionary] = []
	for i: int in _detail_of.size():
		var detail: int = _detail_of[i]
		if detail == NOT_A_DETAIL or detail == owner:
			out.append(_rows[i])
	return out
