class_name WatchFade
extends RefCounted

## When the control room comes and goes for a co-op pilot who is out (#3198, MP-1,
## CMF-3, CMF-8). Two opacities, never both on the move: the view goes `dark`, and
## only in the dark does the `room` come up; it goes the same way back. So neither
## the mine nor a screen is ever seen through a half-shown room.
##
## The room comes by itself once the pilot has read their words for
## `after_seconds`; a press (`toggle`) goes back to the words or to the room, and
## from then on only presses decide. While nobody can be watched (`due` false) the
## room goes, and comes back if it was wanted.
##
## At the end of a level the dark is held until the end screen's own is complete, so
## the two are one. It reads nothing of the game: its owner says what is so (MP-2).

## Opacity of the dark over the view, 0..1.
var dark: float = 0.0
## Opacity of the room, 0..1; above 0 only while `dark` is 1.
var room: float = 0.0
## Whether the pilot is to watch, as opposed to reading their words.
var wanted: bool = false

var _after_seconds: float
var _fade_seconds: float
var _waited: float = 0.0
var _pressed: bool = false


func _init(rules: Dictionary = WatchRules.FALLBACK) -> void:
	_after_seconds = rules["after_seconds"]
	_fade_seconds = rules["fade_seconds"]


## The pilot pressed: to the room, or back to the words.
func toggle() -> void:
	wanted = not wanted
	_pressed = true


## One frame. `due` says that somebody can be watched, `reading` that the words are
## in view (not under an open menu). `screen_up` is whether an end screen is up and
## `screen_dark` how dark it has made the view by itself.
func advance(delta: float, due: bool, reading: bool, screen_up: bool, screen_dark: float) -> void:
	var step: float = maxf(delta, 0.0)
	if due and reading and not wanted and not _pressed:
		_waited += step
		wanted = _waited >= _after_seconds
	var by: float = step / _fade_seconds if _fade_seconds > 0.0 else 1.0
	if wanted and due:
		if dark < 1.0:
			dark = minf(maxf(dark, screen_dark) + by, 1.0)
		else:
			room = minf(room + by, 1.0)
	elif room > 0.0:
		room = maxf(room - by, 0.0)
	elif screen_dark >= 1.0:
		dark = 0.0  # The screen holds the view dark by itself.
	elif not screen_up:
		dark = maxf(dark - by, 0.0)


## Whether anything of it is over the view.
func up() -> bool:
	return dark > 0.0


## Gone at once, and the next time starts with the words again.
func drop() -> void:
	dark = 0.0
	room = 0.0
	wanted = false
	_waited = 0.0
	_pressed = false
