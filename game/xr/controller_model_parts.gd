class_name ControllerModelParts
extends Node3D

## The base of `ControllerModel`: the sizes and offsets of the generic shape's
## parts, each control's leader point and the names of the runtime and vendor
## model nodes (#2126). A file of its own so `controller_model.gd`, which keeps
## building the shape and swapping in the runtime's model, stays well under
## the 300-line limit as remapping adds to it (PLT-5, #1610). Nothing here
## reads or writes input or ship state (ARC-3).

## Where each control's label sits; see `ControlLabelSet` (#147).
const LABEL_POSITIONS: Dictionary = ControlLabelSet.LABEL_POSITIONS

const HANDLE_RADIUS: float = 0.018
const HANDLE_LENGTH: float = 0.10
## The handle leans back from the head, as on most grips.
const HANDLE_TILT_DEGREES: float = 25.0
const HEAD_SIZE: Vector3 = Vector3(0.05, 0.025, 0.06)
const HEAD_OFFSET: Vector3 = Vector3(0.0, 0.015, -0.02)
const STICK_RADIUS: float = 0.009
const STICK_HEIGHT: float = 0.012
const STICK_OFFSET: Vector3 = Vector3(-0.01, 0.033, -0.03)
const BUTTON_RADIUS: float = 0.006
const BUTTON_HEIGHT: float = 0.004
const BUTTON_UPPER_OFFSET: Vector3 = Vector3(0.012, 0.029, -0.015)
const BUTTON_LOWER_OFFSET: Vector3 = Vector3(0.012, 0.029, 0.002)
## Behind the stick, towards the grip. Only the left one is read (reset, #162);
## on the right hand the same place is the system button.
const MENU_RADIUS: float = 0.004
const MENU_OFFSET: Vector3 = Vector3(-0.01, 0.029, 0.012)
const TRIGGER_SIZE: Vector3 = Vector3(0.012, 0.025, 0.012)
const TRIGGER_OFFSET: Vector3 = Vector3(0.0, -0.01, -0.05)
const DETAIL_COLOR: Color = Color(0.15, 0.15, 0.15)
## Hand-local point of each control on the right hand, where its label's
## leader line ends: the top of the stick, the face of each button, the
## trigger, and the outer side of the handle for the grip.
const CONTROL_POINTS: Dictionary = {
	"stick_x": STICK_OFFSET + Vector3(0.0, STICK_HEIGHT * 0.5, 0.0),
	"stick_y": STICK_OFFSET + Vector3(0.0, STICK_HEIGHT * 0.5, 0.0),
	"stick_click": STICK_OFFSET + Vector3(0.0, STICK_HEIGHT * 0.5, 0.0),
	"button_upper": BUTTON_UPPER_OFFSET + Vector3(0.0, BUTTON_HEIGHT * 0.5, 0.0),
	"button_lower": BUTTON_LOWER_OFFSET + Vector3(0.0, BUTTON_HEIGHT * 0.5, 0.0),
	"menu": MENU_OFFSET + Vector3(0.0, BUTTON_HEIGHT * 0.5, 0.0),
	"trigger": TRIGGER_OFFSET,
	"grip": Vector3(HANDLE_RADIUS, -HANDLE_LENGTH * 0.4, 0.01),
}
## Child names of the generic shape, hidden while a runtime model is shown.
const GENERIC_PARTS: PackedStringArray = ["Handle", "Head", "Stick", "ButtonUpper", "ButtonLower", "Menu", "Trigger"]
## The node that asks the runtime for this hand's controller model.
const RUNTIME_MODELS_NAME: String = "RuntimeModels"
## The vendors plugin's Meta render-model node. Only the Quest export fetches
## the plugin, so the class is looked up by name and may be missing.
const VENDOR_MODEL_CLASS: String = "OpenXRFbRenderModel"
const VENDOR_MODEL_NAME: String = "VendorModel"
const VENDOR_MODEL_SETTING: String = "xr/openxr/extensions/meta/render_model"
const VENDOR_MODEL_LOADED: StringName = &"openxr_fb_render_model_loaded"
