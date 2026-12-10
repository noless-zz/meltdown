class_name StatusPanelGaugeRows
extends Node3D

## The status panel's shared look and its gauge rows: hull, shield and energy
## bars (#227) and the meltdown countdown (#315), all fed by one `ShipGauges`
## (#1216). Split out of `StatusPanel` as its base class (#2078) so the panel
## stays short while the hold and compare (LOT-4) grow the console; being a
## base class, every constant and function here is still reached as
## `StatusPanel.<name>` and on the panel itself, so no caller changed.

const ENERGY_LABEL_NAME: String = "EnergyLabel"
const ENERGY_BAR_NAME: String = "EnergyBar"
const ENERGY_TRACK_NAME: String = "EnergyTrack"
const SHIELD_LABEL_NAME: String = "ShieldLabel"
const SHIELD_BAR_NAME: String = "ShieldBar"
const SHIELD_TRACK_NAME: String = "ShieldTrack"
const HULL_LABEL_NAME: String = "HullLabel"
const HULL_BAR_NAME: String = "HullBar"
const HULL_TRACK_NAME: String = "HullTrack"
const MELTDOWN_NAME: String = "Meltdown"

## Metres per font pixel. With `SMALL_FONT` the text is about 1.3 cm tall,
## roughly 1.4 degrees at 0.55 m: comfortably readable on Quest 3.
const PIXEL_SIZE: float = 0.0004
const SMALL_FONT: int = 32
const LARGE_FONT: int = 96
const TEXT_COLOR: Color = Color(0.85, 0.95, 1.0)
const BAR_COLOR: Color = Color(0.3, 0.85, 1.0)
## Shield is a cool blue, set apart from the energy bar's cyan; hull is a warm
## amber. Read by colour at a glance, not by the small labels (#227).
const SHIELD_COLOR: Color = Color(0.4, 0.5, 1.0)
const HULL_COLOR: Color = Color(1.0, 0.72, 0.3)
## At or below this hull fraction the hull label turns `HULL_WARNING_COLOR`.
const HULL_WARNING_FRACTION: float = 0.25
const HULL_WARNING_COLOR: Color = Color(1.0, 0.2, 0.15)
## Under this many seconds the meltdown row turns `HULL_WARNING_COLOR`: the
## same red as a failing hull, so red on the panel always means "act now".
const MELTDOWN_WARNING_SECONDS: float = 30.0
## Rows 2.7 cm apart (#605): what decides the next seconds comes first,
## nearest the line of sight. One weapon row per primary slot follows energy
## (#1210); the hold, then speed and the preset come under the last of them,
## so leaving speed and the preset out (#1207) leaves no gap between drawn
## rows. The top stays where it was, clear of the large preset label.
const ROW_PITCH: float = 0.027
const MELTDOWN_Y: float = 3.5 * ROW_PITCH
const HULL_Y: float = 2.5 * ROW_PITCH
const SHIELD_Y: float = 1.5 * ROW_PITCH
const ENERGY_Y: float = 0.5 * ROW_PITCH
const LABEL_X: float = -0.12
## No depth test, so the panel draws over the nearer shell of cockpit presets
## 1 and 2 (#199): its priority is above the cockpit frame's default 0 and
## well below the reset fade quad's, so the fade still covers it.
const RENDER_PRIORITY: int = 10
## Labels and the filled bar draw above the track, which must never cover them.
const RENDER_PRIORITY_TOP: int = RENDER_PRIORITY + 1

## How many times the countdown row's text was replaced; only tests read it.
var meltdown_text_changes: int:
	get:
		return _meltdown_row.text_changes if _meltdown_row != null else 0

## The gauges last shown (`show_gauges`); full and no countdown at first.
var gauges: ShipGauges = ShipGauges.new()
var _meltdown_row: StatusPanelMeltdownRow
var _hull_label: Label3D
var _energy_bar: PanelBar
var _shield_bar: PanelBar
var _hull_bar: PanelBar


## The energy, shield and hull labels; `StatusPanel` adds them in its own
## order so the panel's children stay as they were.
func _add_gauge_labels() -> void:
	StatusPanelLabels.make(self, ENERGY_LABEL_NAME, Vector3(LABEL_X, ENERGY_Y, 0.0), SMALL_FONT).text = "Energy"
	StatusPanelLabels.make(self, SHIELD_LABEL_NAME, Vector3(LABEL_X, SHIELD_Y, 0.0), SMALL_FONT).text = "Shield"
	_hull_label = StatusPanelLabels.make(self, HULL_LABEL_NAME, Vector3(LABEL_X, HULL_Y, 0.0), SMALL_FONT)
	_hull_label.text = "Hull"


func _add_meltdown_row() -> void:
	_meltdown_row = StatusPanelMeltdownRow.new(
		StatusPanelLabels.make(self, MELTDOWN_NAME, Vector3(LABEL_X, MELTDOWN_Y, 0.0), SMALL_FONT))


func _add_gauge_bars() -> void:
	_energy_bar = PanelBar.new(self, ENERGY_TRACK_NAME, ENERGY_BAR_NAME, BAR_COLOR, ENERGY_Y, RENDER_PRIORITY)
	_shield_bar = PanelBar.new(self, SHIELD_TRACK_NAME, SHIELD_BAR_NAME, SHIELD_COLOR, SHIELD_Y, RENDER_PRIORITY)
	_hull_bar = PanelBar.new(self, HULL_TRACK_NAME, HULL_BAR_NAME, HULL_COLOR, HULL_Y, RENDER_PRIORITY)


## Shows this frame's `ShipGauges` (#1216): the only way the hull, shield and
## energy bars and the countdown row get their values. A hull at or below the
## look's `low_hull_fraction` (#616) turns the hull label and bar
## `HULL_WARNING_COLOR`; no countdown hides its row (#315). Safe every frame.
func show_gauges(p_gauges: ShipGauges) -> void:
	gauges = p_gauges
	_energy_bar.set_fraction(gauges.energy)
	_shield_bar.set_fraction(gauges.shield)
	_shield_bar.set_color(SHIELD_COLOR)  # Undoes last frame's hit flash (#618).
	var hull: float = _hull_bar.set_fraction(gauges.hull)
	var low: bool = hull <= float(StatusPanelLook.shared()["low_hull_fraction"])
	_hull_label.modulate = HULL_WARNING_COLOR if low else TEXT_COLOR
	_hull_bar.set_color(HULL_WARNING_COLOR if low else HULL_COLOR)
	_meltdown_row.show(gauges.countdown)


## Mixes `color` over the hull bar (`hull`) or the shield bar by `amount`,
## 0..1, for a hit (#618). Call it after `show_gauges`, which undoes it.
func flash_bar(hull: bool, color: Color, amount: float) -> void:
	var bar: PanelBar = _hull_bar if hull else _shield_bar
	bar.set_color(bar.color().lerp(color, clampf(amount, 0.0, 1.0)))


func meltdown_visible() -> bool:
	return _meltdown_row.visible()


## Whether the meltdown row shows the warning colour.
func meltdown_warning_shown() -> bool:
	return _meltdown_row.warning_shown()


## The energy bar's length as a fraction of the full bar, 0..1.
func energy_bar_scale() -> float:
	return _energy_bar.fraction()


func shield_bar_scale() -> float:
	return _shield_bar.fraction()


func hull_bar_scale() -> float:
	return _hull_bar.fraction()


## Whether the hull label shows the low-hull warning colour.
func hull_warning_shown() -> bool:
	return _hull_label.modulate == HULL_WARNING_COLOR
