extends RefCounted

## GFX-1 asks for the forward mobile renderer, single-pass stereo and 4x MSAA on
## the headset. All three are lines in project.godot that nothing else reads, so
## an editor save or a hand edit could change one and the build would still run,
## only slower or blurrier in the headset. These checks read the file itself,
## not ProjectSettings: a value left to Godot's default is not written to the
## file, and GFX-1 wants each one stated where a reviewer can see it.
## Fixed foveation is the fourth part of GFX-1 and belongs to #734; it is not
## judged here.

const PROJECT_PATH: String = "res://project.godot"
## The rendering_method values Godot accepts; "mobile" is the forward mobile renderer.
const MOBILE_RENDERER: String = "mobile"
## Godot's msaa_3d enum: 0 off, 1 = 2x, 2 = 4x, 3 = 8x.
const MSAA_4X: int = 2
## Godot's xr/openxr/view_configuration enum: 0 mono, 1 stereo.
const VIEW_STEREO: int = 1


func _load() -> ConfigFile:
	var config: ConfigFile = ConfigFile.new()
	if config.load(PROJECT_PATH) != OK:
		return null
	return config


## Returns "" when `key` in `section` is written in the file and equals `wanted`,
## otherwise a message naming what is wrong.
func _expect(config: ConfigFile, section: String, key: String, wanted: Variant) -> String:
	if not config.has_section_key(section, key):
		return "%s/%s is not set in project.godot (GFX-1 wants it stated, not left to the default)" % [section, key]
	var value: Variant = config.get_value(section, key)
	if value != wanted:
		return "%s/%s is %s, GFX-1 wants %s" % [section, key, str(value), str(wanted)]
	return ""


## The forward mobile renderer is the one GFX-1 names and the one Quest 3's
## frame budget (PRF) is measured against.
func test_renderer_is_forward_mobile() -> String:
	var config: ConfigFile = _load()
	if config == null:
		return "could not read %s" % PROJECT_PATH
	return _expect(config, "rendering", "renderer/rendering_method", MOBILE_RENDERER)


## The headset is an Android device, so Godot reads the `.mobile` override there.
## If it named another renderer the base line above would not matter on Quest.
func test_renderer_is_forward_mobile_on_mobile_devices() -> String:
	var config: ConfigFile = _load()
	if config == null:
		return "could not read %s" % PROJECT_PATH
	return _expect(config, "rendering", "renderer/rendering_method.mobile", MOBILE_RENDERER)


## 4x MSAA is what GFX-1 names: it keeps thin geometry and lit edges from
## shimmering at headset resolution without the cost of 8x.
func test_msaa_3d_is_4x() -> String:
	var config: ConfigFile = _load()
	if config == null:
		return "could not read %s" % PROJECT_PATH
	return _expect(config, "rendering", "anti_aliasing/quality/msaa_3d", MSAA_4X)


## Without OpenXR there is no headset view at all.
func test_openxr_is_enabled() -> String:
	var config: ConfigFile = _load()
	if config == null:
		return "could not read %s" % PROJECT_PATH
	return _expect(config, "xr", "openxr/enabled", true)


## Single-pass stereo: with a stereo view configuration the mobile renderer
## draws both eyes in one multiview pass. Godot 4 has no separate multiview
## switch, so the stereo line is the one to state; mono would show both eyes one image.
func test_view_configuration_is_stereo() -> String:
	var config: ConfigFile = _load()
	if config == null:
		return "could not read %s" % PROJECT_PATH
	return _expect(config, "xr", "openxr/view_configuration", VIEW_STEREO)


## Godot only compiles the XR shader variants, which the multiview pass uses,
## when this is on.
func test_xr_shaders_are_enabled() -> String:
	var config: ConfigFile = _load()
	if config == null:
		return "could not read %s" % PROJECT_PATH
	return _expect(config, "xr", "shaders/enabled", true)
