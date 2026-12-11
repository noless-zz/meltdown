class_name ControlLabelSetStyle
extends Node3D

## The base of `ControlLabelSet`: the constants that style its labels,
## leaders and plates, and the static sizing helpers other files call (#2126).
## A file of its own so `control_label_set.gd`, which keeps the placing and
## fading, stays well under the 300-line limit as remapping adds to it
## (PLT-5, #1610). Nothing here reads or writes input or ship state (ARC-3).

const COLUMN: String = "column"
## Every labelled control. All sit in the column; the value is kept for the
## callers that ask whether a control can be labelled.
const LABEL_POSITIONS: Dictionary = {
	"stick": COLUMN,
	"stick_click": COLUMN,
	"button_upper": COLUMN,
	"button_lower": COLUMN,
	"menu": COLUMN,
	"trigger": COLUMN,
	"grip": COLUMN,
}
## Labels whose leader ends at another control's point: the cross names the
## stick as a whole, whose top is where the stick click's leader ends too.
const POINT_OF: Dictionary = {"stick": "stick_click"}
## Labels whose lines are centred on each other, as a cross must be.
const CENTRED: Array[String] = ["stick"]

## Font size in pixels of the label texture; the layout's `text_deg` sets the
## size in the world. 32 px keeps the glyphs sharp after filtering.
const LABEL_FONT_SIZE: int = 32
## A thin dark outline keeps the white text readable over a bright tunnel.
const LABEL_OUTLINE_SIZE: int = 4
const LABEL_OUTLINE_COLOR: Color = Color(0.0, 0.0, 0.0)
const LEADER_COLOR: Color = Color(1.0, 1.0, 1.0, 0.8)
## The leader stops this short of the text so it never runs into a letter.
const LEADER_GAP: float = 0.003
const LEADER_PREFIX: String = ControlLabelLeader.PREFIX
const BACKING_PREFIX: String = ControlLabelBacking.PREFIX
## Where the eye is assumed before `face` is first called: straight behind the
## hand, upright, as in a neutral pose.
const DEFAULT_EYE_LOCAL: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.5))
## Layers in flight: the default one only, so the base room never draws them.
const FLIGHT_LAYERS: int = 1
## The text one above the fade (`FadeOverlay.RENDER_PRIORITY`), its outline
## just under the text, as Label3D's defaults keep the outline under it.
const BASE_RENDER_PRIORITY: int = Material.RENDER_PRIORITY_MAX

## Width and height, in metres, of `text` as a label draws it at `pixel`
## metres per pixel, outline included. Lines are split at "\n"; the widest
## sets the width.
static func text_size(text: String, pixel: float) -> Vector2:
	var font: Font = ThemeDB.fallback_font
	var pixels: Vector2 = font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FONT_SIZE)
	pixels += Vector2.ONE * 2.0 * LABEL_OUTLINE_SIZE
	return pixels * pixel


## The hand-local point where `control`'s leader ends, on the right hand,
## from the model's `control_points`; zero for an unknown control.
static func control_point(control: String, control_points: Dictionary) -> Vector3:
	return control_points.get(POINT_OF.get(control, control), Vector3.ZERO)
