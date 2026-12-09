extends RefCounted

## The summary line of `bot_escape_sweep.gd`, apart from the sweep so that file
## stays under 300 lines (#2033). `bot_escape_sweep.gd`'s `summary` returns this one.

const Losses := preload("res://tests/bot_sweep_losses.gd")
const SUMMARY_TAG: String = "MELTDOWN_BOT_ESCAPE"


## `MELTDOWN_BOT_ESCAPE {"seeds":N,"cleared":C,"escaped":E,"looped":L,"rate":r}`,
## the rate to four places so the line is the same on every machine. With
## robots, `,"robots_destroyed":D,"lost_before_reactor":B,"timed_out":T,"robots":true`
## follows the rate, so a robot run's line can never be read as the G3 number
## and says how the uncleared seeds ended, then when the lost ones died and the
## median of robots awake then (#534); `,"debris":true` follows when debris was
## placed, and `,"preset_1":true` last when the bot flew in preset-1 mode (#1609).
static func summary(result: Dictionary) -> String:
	var line: String = '%s {"seeds":%d,"cleared":%d,"escaped":%d,"looped":%d,"rate":%.4f' % [
			SUMMARY_TAG, result["seeds"], result["cleared"], result["escaped"],
			result.get("looped", 0), result["rate"]]
	if result.get("robots", false):
		line += ',"robots_destroyed":%d,"lost_before_reactor":%d,"timed_out":%d,"robots":true' % [
				result.get("robots_destroyed", 0), result.get("lost_before_reactor", 0),
				result.get("timed_out", 0)]
		line += Losses.summary_fields(result.get("lost", [] as Array[Dictionary]))
	if result.get("debris", false):
		line += ',"debris":true'
	if result.get("preset_1", false):
		line += ',"preset_1":true'
	return line + "}"
