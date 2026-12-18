class_name AcceptanceWallViewTunnel
extends RefCounted

## Draws the test tunnel for the steps that judge its walls (#2651, LGT-1,
## GFX-1, DEV-6): m6's `wall_centres` and `wall_calm`.
##
## Such a step names no level, and the scene keeps what the step before drew. In
## the headset's `nightly` that was G2's room, so the tunnel steps judged the
## same walls as their `_g2` twins and the tunnel was never judged at all.
##
## It is drawn when the step starts, not when its check judges: the renderer
## learns where new nodes stand only at a frame's end (#2590), and the wall
## detail's fade follows the flight. Only the drawing changes, as a restart onto
## the tunnel does (`LevelSwitch.show_tunnel`); the session is the replay's (MP-2).

## The checks that judge the walls the step's flight was in.
const CHECKS: Array[String] = ["wall_centres", "wall_calm"]


## Whether `step` judges walls and flies a plain replay, which is the tunnel's:
## a step in a level, a seed's level or a run has its own walls drawn.
static func wanted(step: AcceptanceStep) -> bool:
	if step.replay_path == "" or step.level != "" or step.level_seed != AcceptanceStep.NO_SEED \
			or step.run_seed != AcceptanceStep.NO_SEED:
		return false
	return CHECKS.any(step.has_check)


## Draws the test tunnel in `main` when `step` wants it and something else is
## shown. Returns what was shown instead, for the log, or "".
static func draw_for(step: AcceptanceStep, main: Node) -> String:
	var world: Node3D = main as Node3D
	if world == null or not wanted(step):
		return ""
	if world.get_node_or_null(LevelSwitch.TUNNEL_NODE) != null and world.get_node_or_null(LevelView.NODE_NAME) == null:
		return ""
	var shown: String = LevelSwitch.shown(world)
	LevelSwitch.show_tunnel(world, LevelStart.TUNNEL_OFFSET)
	print("%s: %s: drew the test tunnel in place of %s" % [AcceptanceRunner.LOG_PREFIX, step.id, shown])
	return shown
