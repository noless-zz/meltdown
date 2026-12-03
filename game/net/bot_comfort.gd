class_name BotComfort
extends RefCounted

## The bot pilot's preset-1 mode (CMF-5, CMF-3, #1609): no level may need manual
## roll or fast rotation to beat, so the bot can be made to fly without either
## and the sweep then shows the levels are still cleared and escaped.
##
## Roll is always zero, as preset 1 ignores roll input. Preset 1 turns by snaps
## or "slow" pitch (requirements section 3), so its file holds no smooth rate;
## the caps here are the slowest smooth rates any shipped preset allows (preset
## 2's yaw and pitch caps), the slowest a pilot turns on a comfort preset that
## turns smoothly at all. `net/` may not depend on `xr/`, so the values are
## repeated here; `test_bot_preset_one.gd` checks them against the preset files.
##
## It only rewrites the input the bot would send, so the bot still writes no
## state (MP-2), and it is a pure function of that input (ARC-1, ARC-2).

## Fastest yaw the bot asks for in this mode, degrees per second.
const YAW_CAP_DEG_PER_S: float = 60.0
## Fastest pitch the bot asks for in this mode, degrees per second.
const PITCH_CAP_DEG_PER_S: float = 45.0


## `input` with roll removed and yaw and pitch held within the caps. Every
## other field is kept; `input` itself is not changed.
static func limit(input: ShipInput) -> ShipInput:
	var out: ShipInput = ShipInput.new()
	for property: Dictionary in input.get_script().get_script_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var property_name: StringName = StringName(property["name"])
			out.set(property_name, input.get(property_name))
	var pitch_cap: int = cap_q(PITCH_CAP_DEG_PER_S)
	var yaw_cap: int = cap_q(YAW_CAP_DEG_PER_S)
	out.turn_q = Vector3i(clampi(input.turn_q.x, -pitch_cap, pitch_cap),
			clampi(input.turn_q.y, -yaw_cap, yaw_cap), 0)
	return out


## A cap in degrees per second as `ShipInput.turn_q` units (milliradians per second).
static func cap_q(cap_deg_per_s: float) -> int:
	return roundi(deg_to_rad(cap_deg_per_s) * ShipInput.SCALE)
