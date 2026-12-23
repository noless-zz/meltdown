class_name DevMenuRemarksModel
extends RefCounted

## What the dev menu's Remarks page (#2831, part 2 of #2802, DEV-7) shows and
## what a press on it does. No nodes: `DevMenuRemarksPage` draws it.
##
## The list shows the remarks newest first, each with its time, place and
## whether a clip is kept, under a title with the count; then Delete all and
## Back. Confirming a remark shows that one: its picture large and its clip
## played once (the page does both), or the reason from its record when there
## is no clip; then Delete and Back. Delete and Delete all each ask once more:
## the first press arms the row and shows `remarks_confirm_text`, the second
## deletes, and moving to another row disarms it, as Return to base does
## (#1246). Deleting goes through `RemarkStore.delete_one` / `delete_all`.
## The WhatsApp row (#2904) under the remarks returns `SHARE`: the page packs them
## and hands them over, and the row and the lines under the title say how it went
## (`DevMenuRemarksShare`) until another remark is made, opened or deleted.
## "Send to phone" (#2833) under it returns `SEND`: the page offers the
## package on the Wi-Fi and shows its lines while `sending`, with Back only;
## Back returns `STOP` and the list.
##
## Input is the dev menu's named actions (`DevMenuNames`), counted on the frame
## each is pressed. The remark chord is never one of them: its clicks are held
## back before the menu reads the controls (#2830). The aiming hand moves the
## highlight as well (`point_at`, #2871), and an armed delete is dropped when it
## does, as on a step. A list longer than the page scrolls by the stick, just
## enough to keep the highlight in view. Nothing here reads or writes the
## simulation (ARC-3, MP-2): it reads and deletes files in the remarks folder only.

## Rows that are not a remark (a remark's row is its index in `store.records`).
const ROW_BACK: int = -1
const ROW_DELETE_ALL: int = -2
const ROW_DELETE: int = -3
const ROW_SEND: int = -4
const ROW_SHARE: int = -5
## What `press` returns: nothing to do, a remark to show and play, back to the
## dev menu, or a delete was made; start or stop sending to the
## phone, or hand the remarks to WhatsApp.
const NONE: String = ""
const SHOW: String = "show"
const LEAVE: String = "leave"
const DELETED: String = "deleted"
const SEND: String = "send"
const STOP: String = "stop"
const SHARE: String = "share"

var spec: DevMenuSpec
var store: RemarkStore = null
## The remark shown large, by index in `store.records`, or -1 while the list shows.
var showing: int = -1
## True while the page sends to the phone (after `SEND`, until `STOP`).
var sending: bool = false
## The words of the Send row and the title while sending (`RemarkSendRules`).
var send_text: String = RemarkSendRules.FALLBACK["send_text"]
## The WhatsApp row's words and what its last press did.
var share: DevMenuRemarksShare
## The highlighted row's place in `rows()`.
var selected: int = 0
## The list's row shown first on screen, so the highlight stays in view.
var first: int = 0
## True once Delete or Delete all was pressed once: the next press deletes.
var armed: bool = false
## Why the last delete was not whole, or "".
var error: String = ""
## Minutes added to a remark's UTC time to show it; the system's own zone.
var bias_minutes: int = int(Time.get_time_zone_from_system().get("bias", 0))

var _held: Dictionary = {}


func _init(p_spec: DevMenuSpec) -> void:
	spec = p_spec
	share = DevMenuRemarksShare.new(spec)


## Shows the list of `p_store`, its newest remark highlighted. `held` is what is
## held as it opens, so the confirm that opened the page does not count again.
func open(p_store: RemarkStore, held: Dictionary = {}) -> void:
	store = p_store
	showing = -1
	sending = false
	selected = 0
	first = 0
	armed = false
	error = ""
	share.clear()
	_held = held.duplicate()


## The rows that can be highlighted, top to bottom.
func rows() -> Array[int]:
	var shown: Array[int] = []
	if sending:
		shown.append(ROW_BACK)
		return shown
	if showing >= 0:
		shown.assign([ROW_DELETE, ROW_BACK])
		return shown
	var count: int = count()
	for index: int in count:
		shown.append(count - 1 - index)
	if count > 0:
		shown.append(ROW_SHARE)
		shown.append(ROW_SEND)
		shown.append(ROW_DELETE_ALL)
	shown.append(ROW_BACK)
	return shown


func count() -> int:
	return store.records.size() if store != null else 0


## The highlighted row.
func row() -> int:
	var shown: Array[int] = rows()
	return shown[clampi(selected, 0, shown.size() - 1)]


## The rows on screen: at most `lines` of them, scrolled to keep the highlight in view.
func visible_rows(lines: int) -> Array[int]:
	var shown: Array[int] = rows()
	lines = maxi(lines, 1)
	selected = clampi(selected, 0, shown.size() - 1)
	first = clampi(first, maxi(selected - lines + 1, 0), selected)
	return shown.slice(first, first + lines)


## Highlights the row on screen at `line` (0 at the top), which the aiming hand
## points at. True when the highlight moved.
func point_at(line: int) -> bool:
	var at: int = first + line
	if line < 0 or at >= rows().size() or at == selected:
		return false
	selected = at
	armed = false
	return true


## The line above the rows: the count, or the remark shown.
func title() -> String:
	if sending:
		return send_text
	if showing >= 0:
		return when(store.records[showing])
	if count() == 0:
		return spec.remarks_empty_text
	return spec.remarks_title_text.replace("{count}", str(count()))


## The words of `row` (see `rows`).
func row_text(row_id: int) -> String:
	match row_id:
		ROW_BACK:
			return spec.back_text
		ROW_SEND:
			return send_text
		ROW_SHARE:
			return share.row_text()
		ROW_DELETE, ROW_DELETE_ALL:
			if armed and row() == row_id:
				return spec.remarks_confirm_text
			return spec.remarks_delete_text if row_id == ROW_DELETE else spec.remarks_delete_all_text
	return remark_line(store.records[row_id])


## A remark's line on the list: its time, place and whether a clip is kept.
func remark_line(record: RemarkRecord) -> String:
	return "%s %s %s" % [when(record), record.place,
			spec.remarks_clip_text if record.clip != "" else spec.remarks_no_clip_text]


## The lines under the title while one remark shows: where it was made, and why
## there is no clip or picture when one is missing. On the list, why the last
## press on the WhatsApp row handed nothing over.
func detail_lines() -> Array[String]:
	if showing < 0:
		return share.notes
	var lines: Array[String] = []
	var record: RemarkRecord = store.records[showing]
	lines.append(record.place if record.level == "" else "%s, %s" % [record.place, record.level])
	if record.clip == "":
		lines.append(spec.remarks_no_clip_note_text.replace("{reason}", record.clip_note))
	if record.picture == "":
		lines.append(spec.remarks_no_picture_note_text.replace("{reason}", record.picture_note))
	return lines


## `record`'s time as the page shows it: month, day and time of day, in the
## headset's own time zone (the record keeps UTC).
func when(record: RemarkRecord) -> String:
	var unix: int = Time.get_unix_time_from_datetime_string(record.time.trim_suffix("Z"))
	var shown_at: String = Time.get_datetime_string_from_unix_time(unix + bias_minutes * 60, true)
	return shown_at.substr(5, 14) if shown_at.length() >= 19 else record.time


## The remark shown, or null on the list.
func shown_record() -> RemarkRecord:
	return store.records[showing] if showing >= 0 and showing < count() else null


## One frame of named actions; returns `SHOW`, `LEAVE`, `DELETED` or `NONE`.
func press(held: Dictionary) -> String:
	var result: String = NONE
	share.keep_for(count())
	for action: String in DevMenuNames.ACTIONS:
		var down: bool = bool(held.get(action, false))
		var pressed: bool = down and not bool(_held.get(action, false))
		_held[action] = down
		if pressed and result == NONE:
			result = act(action)
	return result


## Acts on `action`, pressed this frame.
func act(action: String) -> String:
	if showing >= count():
		showing = -1  # The store was changed under the page.
	match action:
		DevMenuNames.UP, DevMenuNames.DOWN:
			selected = clampi(selected + (-1 if action == DevMenuNames.UP else 1), 0, rows().size() - 1)
			armed = false
		DevMenuNames.CONFIRM:
			return _confirm()
	return NONE


func _confirm() -> String:
	var chosen: int = row()
	match chosen:
		ROW_BACK:
			if sending:
				sending = false
				_to_list(count() - 1)
				selected = maxi(rows().find(ROW_SEND), 0)
				return STOP
			if showing < 0:
				return LEAVE
			_to_list(showing)
			return NONE
		ROW_DELETE, ROW_DELETE_ALL:
			armed = not armed
			if armed:
				return NONE
			var at: int = showing
			share.clear()
			error = store.delete_one(showing) if chosen == ROW_DELETE else store.delete_all()
			_to_list(at)
			return DELETED
		ROW_SHARE:
			return SHARE
		ROW_SEND:
			share.clear()
			sending = true
			selected = 0
			first = 0
			return SEND
	share.clear()
	showing = chosen
	selected = 0
	first = 0
	armed = false
	return SHOW


## Back to the list, highlighting the remark at `index` (oldest-first), or the
## nearest still listed.
func _to_list(index: int) -> void:
	showing = -1
	armed = false
	first = 0
	var shown: Array[int] = rows()
	selected = shown.find(clampi(index, 0, count() - 1)) if count() > 0 else 0
	selected = maxi(selected, 0)
