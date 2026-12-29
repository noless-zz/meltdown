class_name ShaftTakenShown
extends RefCounted

## Keeps a co-op team's shaft panel up for a moment to say how the shaft was
## taken (#2921, #3155, RUN-1, MP-1, CMF-8). Split from `ShaftChoiceWiring`,
## beside `ShaftVoteShown`, which words it.
##
## How the shaft was taken shows for `taken_seconds`, and
## nothing waits for that: the restart is answered at once, the dig is put
## away as before, and the still panel stays up over the dark while the level is
## built. Whatever of the time the build has not used runs after it;
## then the panel closes and the fade in starts. A solo panel, or that of the
## last pilot in a co-op game, closes at once.

## Seconds it still shows how the shaft was taken; 0 while it does not.
var _left: float = 0.0


func showing() -> bool:
	return _left > 0.0


## Marks the shaft `team` took and says how. False, showing nothing, when
## `ShaftVoteShown.settle` has nothing to say.
func start(model: ShaftPanelModel, team: CoopRun, picks: Dictionary) -> bool:
	if not ShaftVoteShown.settle(model, team, picks):
		return false
	_left = float(picks["taken_seconds"])
	return true


## One frame of the panel that only says how the shaft was taken; false once its
## time is up and the panel should close.
func keep(model: ShaftPanelModel, panel: ShaftPanel, head_point: Transform3D, xr_running: bool, seconds: float) -> bool:
	_left -= seconds
	if _left <= 0.0:
		return false
	if panel != null:
		panel.transform = head_point
		panel.show_model(model, xr_running)
	return true


func stop() -> void:
	_left = 0.0
