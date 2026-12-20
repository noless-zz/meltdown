class_name AcceptanceWallCalmStill
extends RefCounted

## Holds still, for the `wall_calm` check's draw, every part of the picture that
## moves with the engine's frame time rather than the replay's ticks (#2721,
## GFX-2, CMF-1, DEV-6). The runner flies one tick per frame, but these parts
## age by the real time of each frame, so on a software renderer, where a frame
## takes as long as it takes, the same replay ended with them in a different
## state each run and the flight pose's spread moved with them:
##
## - the comfort vignette (CMF-1), hidden as `wall_centres` hides it;
## - the reactor's pulse, which lights the walls of its room: set to the top of
##   its pulse, `pulse_phase` 0, and put back;
## - spark bursts, flashes and scorch marks, the muzzle lamps and the slowly
##   spinning salvage and components: their renderer instances are hidden;
## - particles, which the GPU runs on its own clock: hidden too.
##
## Only renderer instances and the reactor's view phase change, and `release`
## puts back each one as it was, so the scene shows what it showed (CMF-6).
## Nothing here reads or writes the session (ARC-1, MP-2).

## Nodes whose drawn parts age by the frame time, by class.
const AGEING: Array[String] = ["BoltSparks", "BoltFlashes", "BoltScorches", "SalvageView", "ComponentView"]

## The vignettes hidden (`AcceptanceWallView.vignettes`).
var vignettes: Array[MeshInstance3D] = []
## Every other renderer instance hidden, and each reactor with the phase it had.
var hidden: Array[VisualInstance3D] = []
var reactors: Dictionary[ReactorView, float] = {}
## Called with (vignettes, hidden) to hide or show the vignettes; tests watch it.
var hide_vignettes: Callable = AcceptanceWallView.hide_vignettes


## Holds `root`'s moving parts still; `release` puts them back.
func hold(root: Node) -> void:
	vignettes = AcceptanceWallView.vignettes(root)
	hide_vignettes.call(vignettes, true)
	if root == null:
		return
	for node: Node in root.find_children("*", "", true, false):
		if node is ReactorView:
			var reactor: ReactorView = node as ReactorView
			reactors[reactor] = reactor.pulse_phase
			reactor.pulse_phase = 0.0
			reactor.advance(0.0)
		elif node is GPUParticles3D or node is CPUParticles3D or _muzzle_lamp(node) or _under_ageing(node):
			var shown: VisualInstance3D = node as VisualInstance3D
			if shown != null and not hidden.has(shown):
				hidden.append(shown)
				RenderingServer.instance_set_visible(shown.get_instance(), false)


## Puts back everything `hold` changed, as the nodes say it should be drawn.
func release() -> void:
	hide_vignettes.call(vignettes, false)
	for shown: VisualInstance3D in hidden:
		if is_instance_valid(shown):
			RenderingServer.instance_set_visible(shown.get_instance(), drawn(shown))
	for reactor: ReactorView in reactors:
		if is_instance_valid(reactor):
			reactor.pulse_phase = reactors[reactor]
			reactor.advance(0.0)
	vignettes.clear()
	hidden.clear()
	reactors.clear()


## Whether the renderer draws `shown` when nothing holds it: shown in the tree,
## and for a light, not held dark by the light budget.
static func drawn(shown: VisualInstance3D) -> bool:
	if shown is Light3D and LightBudgetDraw.is_dark(shown as Light3D):
		return false
	return shown.is_visible_in_tree()


static func _muzzle_lamp(node: Node) -> bool:
	return node is Light3D and String(node.name).begins_with(BoltLights.MUZZLE_PREFIX)


static func _under_ageing(node: Node) -> bool:
	if not node is VisualInstance3D:
		return false
	var parent: Node = node.get_parent()
	while parent != null:
		var script: Script = parent.get_script() as Script
		if script != null and AGEING.has(String(script.get_global_name())):
			return true
		parent = parent.get_parent()
	return false
