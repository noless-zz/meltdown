class_name DevMenuRemarksShare
extends RefCounted

## The Remarks page's WhatsApp row (#2904, part 4 of #2888, DEV-7): one press
## packs every remark once (`RemarkPackage`, #2832) and hands that package to
## `RemarkShare` (#2902), and this keeps what the page then says.
##
## The row's own words say how it went. "Handed to" is all the game knows: only
## the pilot sees whether he then sent it. When nothing took the package, `notes`
## says why, cut to the page's two spare lines; the whole reason is in the log.
## Off Android nothing is packed. It knows nothing of the simulation (ARC-3).

## Lines the page has free under its title, and how long one may be: about the
## address line of "Send to phone", so the page grows no wider.
const NOTE_LINES: int = 2
const NOTE_CHARS: int = 44
const CUT: String = "..."

var spec: DevMenuSpec
var share: RemarkShare = RemarkShare.new()
## Why the last press handed nothing over, for the lines under the title.
var notes: Array[String] = []
## True when the last press handed nothing over.
var failed: bool = false
## How many presses there were since the start, so the menu's sounds hear one
## that leaves the words as they were.
var presses: int = 0

## The row's words after a press, or "" before one.
var _words: String = ""
## How many remarks there were at the press: with another count the words are old.
var _count: int = 0


func _init(p_spec: DevMenuSpec) -> void:
	spec = p_spec


## The row's words: what it does, or how the last press went.
func row_text() -> String:
	return _words if _words != "" else spec.remarks_share_text


## Forgets the last press.
func clear() -> void:
	_words = ""
	notes = []
	failed = false


## Forgets the last press once there are other remarks than it handed over.
func keep_for(count: int) -> void:
	if count != _count:
		clear()


## One press: packs `store` with `package`, named for `build`, and hands it over.
func press(store: RemarkStore, build: String, package: RemarkPackage) -> void:
	clear()
	presses += 1
	_count = store.records.size()
	if share.android == null:
		share.share("")  # Says that it works on the headset only; nothing is packed for that.
		_not_handed(spec.remarks_share_off_text, share.text)
		return
	var path: String = package.make(store, build)
	if path == "":
		_not_handed(spec.remarks_share_unpacked_text, package.reason)
	elif share.share(path):
		_words = spec.remarks_shared_text.replace("{app}", share.taken_by)
	else:
		_not_handed(spec.remarks_share_refused_text, share.text)


func _not_handed(words: String, why: String) -> void:
	failed = true
	_words = words
	notes = wrapped(why)
	print("Meltdown: remarks page: nothing handed over: ", why)


## `text` on at most `NOTE_LINES` lines, broken between words; `CUT` ends it
## where words were left out.
static func wrapped(text: String) -> Array[String]:
	var lines: Array[String] = [""]
	for word: String in text.split(" ", false):
		var longer: String = word if lines[-1] == "" else "%s %s" % [lines[-1], word]
		if longer.length() <= NOTE_CHARS:
			lines[-1] = longer
		elif lines[-1] == "":
			lines[-1] = longer.left(NOTE_CHARS - CUT.length()) + CUT
		elif lines.size() == NOTE_LINES:
			lines[-1] = lines[-1].left(NOTE_CHARS - CUT.length()) + CUT
			break
		else:
			lines.append(word if word.length() <= NOTE_CHARS else word.left(NOTE_CHARS - CUT.length()) + CUT)
	return lines
