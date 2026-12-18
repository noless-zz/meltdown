extends RefCounted

## The render scaler's switch (#1503, #1614, GFX-7, PRF-1, CMF-8): the shipped
## file has scaling on with the owner's floor of 0.8. Off, a headset viewport is
## held at exactly 1.0, even one an earlier frame left lowered, and no render
## times are measured. A flat viewport is left alone either way.


func _off() -> RenderScaler:
	return RenderScaler.new(RenderScaleController.new(RenderScaleTable.new()))


func _xr_viewport(scale: float) -> SubViewport:
	var viewport: SubViewport = SubViewport.new()
	viewport.use_xr = true
	viewport.scaling_3d_scale = scale
	return viewport


func test_the_shipped_scaler_is_on_with_a_floor_of_0_8() -> String:
	var scaler: RenderScaler = RenderScaler.new()
	var table: RenderScaleTable = scaler.controller.table
	scaler.free()
	if not table.enabled or table.floor_scale != 0.8 or table.ceiling != 1.0 or table.error != "":
		return "the shipped scaler: enabled %s, %s..%s, error \"%s\"" % [table.enabled, table.floor_scale,
			table.ceiling, table.error]
	return ""


func test_off_holds_a_headset_viewport_at_full_scale() -> String:
	var scaler: RenderScaler = _off()
	var viewport: SubViewport = _xr_viewport(0.7)
	RenderScaler.in_use = 0.7
	var after: Array[float] = []
	for i: int in 120:
		scaler.tick(viewport)
		after.append(viewport.scaling_3d_scale)
	var shown: float = RenderScaler.in_use
	var measuring: bool = scaler._measuring.is_valid()
	viewport.free()
	scaler.free()
	RenderScaler.in_use = 1.0
	if after.min() != 1.0 or after.max() != 1.0:
		return "a lowered headset viewport went %s..%s, not 1.0" % [after.min(), after.max()]
	if shown != 1.0:
		return "the dev menu would show %s" % shown
	if measuring:
		return "render times are measured while scaling is off"
	return ""


func test_off_leaves_a_flat_viewport_alone() -> String:
	var scaler: RenderScaler = _off()
	var viewport: SubViewport = SubViewport.new()
	viewport.scaling_3d_scale = 0.8
	scaler.tick(viewport)
	var kept: float = viewport.scaling_3d_scale
	viewport.free()
	scaler.free()
	if not is_equal_approx(kept, 0.8):
		return "a flat viewport was changed to %s" % kept
	return ""
