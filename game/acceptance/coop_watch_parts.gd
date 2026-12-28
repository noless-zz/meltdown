class_name CoopWatchParts
extends CoopHostParts

## `CoopHostParts` for a hosted game the scene itself flies (#3199, PRF-9): there the
## game runs inside the scene's own frame. The own ship's ticks, which the scene's
## simulation clock sees, are then a part of the session's time, so they may leave the
## view update once only; and the mark after the game's ticks (`session_copies`) holds
## the rest of the session, which is no view work.

const SESSION_MARK: StringName = &"session_copies"


func _frame_drawn() -> void:
	super()
	var session_ms: float = 0.0
	for part: String in _last_session:
		session_ms += _last_session[part] / 1000.0
	_last[0] += _last[1]
	if _last_views.has(SESSION_MARK):
		_last_views[SESSION_MARK] = maxi(_last_views[SESSION_MARK] - roundi((session_ms - _last[1]) * 1000.0), 0)
