class_name MainDevice
extends RefCounted

## The device side of the main scene (#2029, PLT-2, PLT-4): starts the OpenXR
## session when a runtime is present, else the flat window, and samples a
## frame's raw controls from the controllers or the keyboard. Split out of
## `main.gd` to keep it under 300 lines; it reads devices only and never
## writes simulation state (MP-2, ARC-3).


## Joins `host`, the main scene, to the OpenXR session when one is
## initialised, else asks `recentre` for the flat window's recentre. The
## session's signals reach `host`'s handlers by name.
static func start(host: Node, recentre: HeadRecentre) -> void:
	var xr: XRInterface = XRServer.find_interface("OpenXR")
	if xr != null and xr.is_initialized():
		# The headset compositor paces frames; desktop vsync would fight it.
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		host.get_viewport().use_xr = true
		var openxr: OpenXRInterface = xr as OpenXRInterface
		if openxr != null:
			openxr.session_begun.connect(Callable(host, "_on_session_begun").bind(openxr))
			openxr.session_visible.connect(Callable(host, "on_session_visible"))
			openxr.session_focussed.connect(Callable(host, "on_session_focussed"))
			openxr.session_loss_pending.connect(Callable(host, "on_session_loss_pending"))
			openxr.session_stopping.connect(Callable(host, "on_session_stopping"))
			openxr.pose_recentered.connect(recentre.request)
			XrPerfLevels.watch(openxr)  # Steady clocks for the frame budget (#2239).
		print("Meltdown: OpenXR session active")
	else:
		recentre.request()
		print("Meltdown: running flat (no OpenXR session)")


## This frame's raw values: the controllers while an XR session runs, else the keyboard (PLT-4).
static func sample(xr_running: bool, controllers: ControllerSampler, keyboard: KeyboardSampler) -> Dictionary:
	ViewPartTimes.begin()
	var values: Dictionary = controllers.sample() if xr_running and controllers != null else _keys(keyboard)
	ViewPartTimes.lap(&"controls")
	return values


static func _keys(keyboard: KeyboardSampler) -> Dictionary:
	var pressed: Array[int] = []
	for key: int in keyboard.used_keys():
		if Input.is_physical_key_pressed(key):
			pressed.append(key)
	var values: Dictionary = keyboard.sample(pressed)
	if Input.is_physical_key_pressed(ResetHold.KEYBOARD_KEY):
		values["buttons"][ResetHold.KEYBOARD_BUTTON] = true
	return values
