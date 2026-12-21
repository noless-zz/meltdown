class_name AcceptanceStepSkin
extends RefCounted

## A step's `skin` (#2788, SKN-2, SKN-3, PRF-1, PRF-2, PRF-6, DEV-8): the step
## flies with that skin pack on, so a frame step measures what a pack costs on
## the headset. Under `default` most surfaces read no picture; under a pack the
## walls, cockpit, robots, props and hazards all do.
##
## The pack goes on when the step's scene is set up (`AcceptanceChecks.begin_scene`),
## before the step's first frame and so before any sampled one. When the step
## ends (passed, failed or timed out, `AcceptanceChecks.end_step`) the pack in
## use before it is put back. The pilot's saved choice (`SkinChoice`) is never
## read or written: only `Skins.apply` is called, which keeps nothing.
##
## A pack that is unknown or refused leaves `default` on the surfaces, so the
## step must not measure that in the pack's place: `problem` holds the pack's
## reason, the step's frame samplers are dropped and its `frame_budget` and
## `skin_frames` checks fail with that reason.
##
## In a suite: `"skin": "<pack id>"`, with a replay. View only: the step's pinned
## hash shows the simulation is untouched (SKN-2, ARC-3).

const KEY: String = "skin"
const LOG_PREFIX: String = "Meltdown: acceptance: skin"

## The pack the step asked for.
var pack_id: String = ""
## The pack in use before the step, put back when it ends.
var before_id: String = ""
## "" or why the pack could not be put on, naming it.
var problem: String = ""
## The pack in use on the step's first frame after the one it started on: the
## first a frame sampler counts. "" until that frame.
var first_frame_id: String = ""
## Picture memory of the pack's textures as `SkinPack` counts it (RGBA8, full
## mip chain); 0 under `default`, which reads no picture.
var picture_bytes: int = 0
## Whether `restore` has run, so a step's end puts the pack back once.
var restored: bool = false


## Reads `skin` from a step's JSON into `step`; "" or the problem, with the field named.
static func parse_step(data: Dictionary, field: String, step: AcceptanceStep) -> String:
	if not data.has(KEY):
		return ""
	var where: String = "%s.%s" % [field, KEY]
	if typeof(data[KEY]) != TYPE_STRING or not AcceptanceSuite.is_plain_name(str(data[KEY])):
		return "%s: must be a pack id of a-z, 0-9, '_' and '-'" % where
	if str(data[KEY]) == Skins.DEFAULT_ID:
		return "%s: every step flies %s already; name a pack" % [where, Skins.DEFAULT_ID]
	if step.replay_path == "":
		return "%s: only used with a replay, which the step does not list" % where
	step.skin = data[KEY]
	return ""


## Puts `step`'s pack on, or returns null when the step names none.
static func apply(step: AcceptanceStep) -> AcceptanceStepSkin:
	if step.skin == "":
		return null
	var held: AcceptanceStepSkin = AcceptanceStepSkin.new()
	held.pack_id = step.skin
	held.before_id = Skins.active_id()
	var reason: String = Skins.apply(step.skin)
	if reason != "":
		held.problem = reason if reason.contains(step.skin) else "skin pack %s refused: %s" % [step.skin, reason]
		print("%s: %s; nothing is measured in its place" % [LOG_PREFIX, held.problem])
		return held
	held.picture_bytes = active_picture_bytes()
	print("%s: %s on for step %s (%d picture bytes), %s before" % [LOG_PREFIX, step.skin, step.id,
		held.picture_bytes, held.before_id])
	return held


## Picture memory of the pack in use, by its textures' widths as `SkinPack` counts them.
static func active_picture_bytes() -> int:
	var bytes: int = 0
	for target: String in Skins.slot_list()["targets"]:
		for kind: String in SkinSlots.TEXTURE_KINDS:
			var texture: Texture2D = Skins.texture("%s.%s" % [target, kind])
			if texture != null:
				bytes += SkinPack.texture_bytes(texture.get_width())
	return bytes


## One frame of the step; the first after the one it started on is remembered.
func add_frame(step_was_running: bool) -> void:
	if step_was_running and first_frame_id == "":
		first_frame_id = Skins.active_id()


## Puts the pack in use before the step back, once. "" or why it was refused,
## which leaves `default` on as `Skins.apply` does.
func restore() -> String:
	if restored:
		return ""
	restored = true
	var reason: String = Skins.apply(before_id)
	if reason != "":
		push_warning("%s: %s could not be put back: %s" % [LOG_PREFIX, before_id, reason])
	return reason
