class_name SkinPreviewScenes
extends Node

## Builds the painted rooms between flights for the skin preview scene (#2726,
## part of #1945; SKN-1, SKN-5): the carrier's hangar as it digs (`DigScene`;
## `DockScene` shows the same walls), the end screens' room (`EndScreenScene`)
## and the hangar wall round the launch iris (`ExitIrisLaunch`). They are the
## game's own scene classes, posed once by their own calls as their owners in
## the game pose them, so the preview shows what the game draws in a pack.
##
## It lives in `xr/` because two of them do, and `view/` may not depend on
## `xr/`; the preview scene file puts this node beside the preview, which hands
## `build` and `refresh` to its stage (as `SkinPreviewCockpit`). Each scene
## stands at the origin facing -Z, where the preview's camera is the pilot's
## head. It reads no session and changes no setting (ARC-3).

## The pose shown: a dig part way down, between two levels of a run.
const PRESET: int = 1
const DIG_DEPTHS: Vector2i = Vector2i(2, 3)
const DIG_PLACE: Vector3i = Vector3i(3, 6, 3)
const DIG_SECONDS: float = 1.25
## How open the launch iris stands: wall, blades and rock all show.
const IRIS_OPENNESS: float = 0.5


## The scene `id` (one of `SkinPreviewViews.SCENES`), or null for another.
func build(id: String) -> Node3D:
	match id:
		SkinPreviewViews.SCENE_DIG:
			var dig: DigScene = DigScene.new()
			dig.start(PRESET, Transform3D.IDENTITY, DIG_DEPTHS.x, DIG_DEPTHS.y, DIG_PLACE)
			dig.advance(DIG_SECONDS)
			refresh(dig)
			return dig
		SkinPreviewViews.SCENE_END_SCREEN:
			var room: EndScreenScene = EndScreenScene.new(EndScreenSceneLook.load_file())
			refresh(room)
			return room
		SkinPreviewViews.SCENE_LAUNCH:
			var launch: ExitIrisLaunch = ExitIrisLaunch.new()
			launch.start(Transform3D.IDENTITY)
			refresh(launch)
			return launch
	return null


## Shows `scene`'s pose again. The game does so every frame, and that is when
## these scenes put a pack on or take it off; the preview does it when the
## pack changes. The end screen shows its banner, so it is judged too (SKN-2).
func refresh(scene: Node3D) -> void:
	if scene is DigScene:
		(scene as DigScene).show_frame()
	elif scene is EndScreenScene:
		(scene as EndScreenScene).show_scene(EndScreenScene.BANNER_WON, 1.0)
	elif scene is ExitIrisLaunch:
		(scene as ExitIrisLaunch).show_at(IRIS_OPENNESS, 1.0)
