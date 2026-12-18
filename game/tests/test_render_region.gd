extends RefCounted

## The render region dynamic resolution draws in (#1614, GFX-7, CMF-8): the
## view is the same at scale 0.8 and 1.0, only with fewer pixels. The whole
## view is drawn into the rectangle the headset shows, and the viewport's own
## 3D scale, which magnified the picture on the Quest (#1503), stays 1.0.

const EYE: Vector2i = Vector2i(2064, 2208)
const CENTRE: Vector3 = Vector3(0.3, -0.2, -2.0)
const HALF_SIZE: float = 0.25

## Every region the scaler sent.
var _sent: Array[Rect2i] = []


static func _projection() -> Projection:
	return Projection.create_perspective(95.0, float(EYE.x) / float(EYE.y), 0.05, 100.0)


func _region(target: Vector2i = EYE) -> RenderRegion:
	_sent.clear()
	var region: RenderRegion = RenderRegion.new()
	region.target_size = func() -> Vector2i: return target
	region.send = func(next: Rect2i) -> void: _sent.append(next)
	return region


## Where a square ahead of the pilot is in the view, as shares of it: drawn
## into `drawn` pixels and shown stretched over the eye from `shown` pixels.
static func _seen(drawn: Vector2i, shown: Vector2i) -> Rect2:
	var rect: Rect2 = AcceptanceMagnify.expected_rect(_projection(), CENTRE, HALF_SIZE, drawn)
	return Rect2(rect.position / Vector2(shown), rect.size / Vector2(shown))


func test_the_view_is_the_same_at_every_scale() -> String:
	var viewport: SubViewport = SubViewport.new()
	viewport.use_xr = true
	viewport.scaling_3d_scale = 0.7  # As an older build left it.
	var scaler: RenderScaler = RenderScaler.new()
	scaler.region = _region()
	var full: Rect2 = _seen(EYE, EYE)
	var problem: String = ""
	for scale: float in [1.0, 0.9, 0.8]:
		scaler.apply(viewport, scale)
		var region: Rect2i = _sent[-1]
		var shown: Vector2i = EYE if region == RenderRegion.WHOLE else region.size
		# The viewport is not scaled, so the engine draws straight into the region shown.
		var seen: Rect2 = _seen(shown, shown)
		if viewport.scaling_3d_scale != 1.0:
			problem = "at %s the viewport's own 3D scale is %s" % [scale, viewport.scaling_3d_scale]
		elif RenderScaler.in_use != scale:
			problem = "at %s the scale in use is %s" % [scale, RenderScaler.in_use]
		elif absf(float(shown.x) / EYE.x - scale) > 0.001 or absf(float(shown.y) / EYE.y - scale) > 0.001:
			problem = "at %s the region is %s of %s" % [scale, shown, EYE]
		elif not seen.position.is_equal_approx(full.position) or not seen.size.is_equal_approx(full.size):
			problem = "at %s a square is seen at %s, at full scale at %s" % [scale, seen, full]
		if problem != "":
			break
	viewport.free()
	scaler.free()
	RenderRegion.share = Vector2.ONE
	RenderScaler.in_use = 1.0
	return problem


func test_the_same_measure_shows_the_old_zoom() -> String:
	# #1503: a 0.7 region drawn unscaled in a 0.7 buffer, stretched over the eye
	# picture, then shown at its old size. The square must come out too big.
	var part: Vector2i = Vector2i(Vector2(EYE) * 0.7)
	var ratio: float = _seen(EYE, part).size.x / _seen(EYE, EYE).size.x
	return "" if absf(ratio - 1.0 / 0.7) < 0.01 else "the zoom measures %s, want 1.43" % ratio


func test_a_region_is_sent_once_per_change_and_put_back() -> String:
	var region: RenderRegion = _region()
	for scale: float in [1.0, 1.0, 0.8, 0.8, 1.0, 0.9]:
		region.show(scale)
	region.reset()
	region.reset()
	var want: Array[Rect2i] = [Rect2i(), Rect2i(0, 0, 1651, 1766), Rect2i(), Rect2i(0, 0, 1857, 1987), Rect2i()]
	if _sent != want:
		return "sent %s, want %s" % [_sent, want]
	return "" if RenderRegion.share == Vector2.ONE else "the share stayed %s" % RenderRegion.share


func test_a_region_never_leaves_the_eye_picture() -> String:
	for target: Vector2i in [Vector2i(1, 1), Vector2i(3, 5), Vector2i(128, 128), EYE]:
		for scale: float in [0.5, 0.8, 0.9999, 1.0, 1.5]:
			var region: Rect2i = RenderRegion.for_scale(target, scale)
			if region == RenderRegion.WHOLE and scale >= 1.0:
				continue
			if region.size.x < 1 or region.size.y < 1 or not Rect2i(Vector2i.ZERO, target).encloses(region):
				return "%s at %s gave %s" % [target, scale, region]
	return ""


func test_before_the_headset_has_a_picture_nothing_is_sent() -> String:
	var region: RenderRegion = _region(Vector2i.ZERO)
	var used: float = region.show(0.8)
	var plain: float = RenderRegion.new().show(0.8)  # No OpenXR here.
	if used != 1.0 or plain != 1.0 or not _sent.is_empty():
		return "used %s and %s, sent %s" % [used, plain, _sent]
	return ""


func test_only_the_scaler_sets_the_region() -> String:
	if ProjectSettings.get_setting(RenderRegion.PLUGIN_SETTING, true) != false:
		return "%s must be false in project.godot: the plugin turns it on by itself" % RenderRegion.PLUGIN_SETTING
	return ""


func test_a_read_back_picture_is_cut_to_the_drawn_part() -> String:
	var size: Vector2i = Vector2i(400, 400)
	var region: RenderRegion = _region(size)
	region.show(0.8)
	var ahead: Vector3 = Vector3(0.0, 0.0, -2.0)
	var view: Projection = Projection.create_perspective(90.0, 1.0, 0.05, 100.0)
	var drawn: Rect2 = AcceptanceMagnify.expected_rect(view, ahead, HALF_SIZE, Vector2i(320, 320))
	var picture: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	picture.fill(Color(0.05, 0.06, 0.08))
	picture.fill_rect(Rect2i(drawn), AcceptanceMagnify.TARGET_COLOUR)
	picture.set_meta(AcceptanceEyeImage.META_SOURCE, AcceptanceEyeImage.SOURCE_VIEWPORT)
	var part: Image = AcceptanceEyeImage.drawn_part(picture)
	picture.set_meta(AcceptanceEyeImage.META_SOURCE, AcceptanceEyeMirror.SOURCE)
	var mirror: Image = AcceptanceEyeImage.drawn_part(picture)
	var reason: Variant = AcceptanceEyeImage.drawn_part("no picture")
	region.reset()
	if part.get_size() != Vector2i(320, 320) or AcceptanceEyeImage.source_of(part) != AcceptanceEyeImage.SOURCE_VIEWPORT:
		return "the drawn part is %s from \"%s\"" % [part.get_size(), AcceptanceEyeImage.source_of(part)]
	if mirror.get_size() != size or reason != "no picture":
		return "the mirror's picture is %s, a reason became %s" % [mirror.get_size(), reason]
	var expected: Rect2 = AcceptanceMagnify.expected_rect(view, ahead, HALF_SIZE, part.get_size())
	var verdict: Array = AcceptanceMagnify.judge(expected, AcceptanceMagnify.measure(part, expected), 0.06, {})
	return "" if verdict[0] == AcceptanceReport.RESULT_PASS else "gave %s" % [verdict]
