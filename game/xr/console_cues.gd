class_name ConsoleCues
extends RefCounted

## What the console's read-outs say for a moment after something happens
## (#1597, CRF-1, CRF-2, SLV-1, SLV-3, PLT-2). The owner saw "Miner aboard"
## flash on the Hold line, took it for a component, and then missed it in
## Carried. So each moment now shows on the line it is about:
##
## - a rescued miner on the Miners read-out ("Miner aboard: 2"), never on Hold;
## - a component pickup on the Carried read-out with its kind and new count
##   ("+1 Circuit Shards: 3"), never on Hold;
## - a part leaving the hold on the Held read-out, saying why: slotted,
##   replaced or dumped; a part arriving says it was picked up;
## - the alarm chime (#2540) on the Alarm read-out, saying what the step it
##   sounds for means ("Noise woke the mine"), for the look's alarm seconds.
##
## Each cue stays `cue_seconds` and draws its value in `cue_color`; a newer
## cue on the same line restarts it. Words, time and colour are data
## (`ConsoleCueLook`, ARC-4). It reads the hold's and the tally's own reading
## of two frames of plain copies, so it writes nothing back (MP-2).

## The look in use; a rejected file leaves the defaults.
var look: ConsoleCueLook
## Each line's cue words, by `CockpitReadout` kind (HELD, CARRIED, MINERS).
var texts: Dictionary[String, String] = {}
## Seconds each line's cue has left, by the same kinds; 0 or absent when none.
var seconds_left: Dictionary[String, float] = {}
## The newest cues started, "<kind>: <words>" in order, at most
## `look.max_logged` of them: a 25-minute run (PRF-3), or several without a
## restart, would otherwise grow it for the whole session (#1994, PRF-6).
## Readers take what they need through `since`.
var started: Array[String] = []
## Every cue ever started, dropped or not; a reader's mark is a value of it.
var started_count: int = 0
## Where the acceptance step now flying began (`AcceptancePickupCounts`).
var step_mark: int = 0
## Alarm chimes heard since built, each one cue on the Alarm read-out (#2540).
var alarm_heard: int = 0


## `p_look` defaults to the shipped file.
func _init(p_look: ConsoleCueLook = null) -> void:
	look = p_look if p_look != null else ConsoleCueLook.load_file()


## Runs the cues down by `delta`, then starts the cues for what `messages`
## and `tally` saw on this frame (either may be null).
func take(messages: HoldMessages, tally: StatusPanelTally, delta: float) -> void:
	for kind: String in seconds_left:
		seconds_left[kind] = maxf(seconds_left[kind] - maxf(delta, 0.0), 0.0)
	if messages != null and messages.reason != HoldMessages.NONE:
		_start(CockpitReadout.HELD, _held_words(messages))
	if tally == null:
		return
	if tally.last_miner_rise > 0:
		_start(CockpitReadout.MINERS, look.texts["miners_text"].replace("{count}", str(tally.miners)))
	var kinds: Array[String] = StatusPanelTally.sorted_ids(tally.last_rises)
	if not kinds.is_empty():
		var kind: String = kinds[0]
		_start(CockpitReadout.CARRIED, look.texts["carried_text"]
			.replace("{rise}", str(tally.last_rises[kind])).replace("{name}", tally.name_of(kind))
			.replace("{count}", str(tally.carried.get(kind, 0))))


## Starts the Alarm read-out's line for each alarm chime in `events`, one
## advance's events: the chime is the `ALARM_RAISED` cue (`SoundCues`), and
## its `magnitude` is the alarm step just reached (#2540, RUN-6, AUD-3).
func hear(events: Array[SimEvent]) -> void:
	for event: SimEvent in events:
		if event.kind == SimEvent.Kind.ALARM_RAISED:
			alarm_heard += 1
			_start(CockpitReadout.ALARM, look.alarm.line_for(event.magnitude), look.alarm.seconds)


## The cues started after `mark` (an earlier `started_count`) that the log
## still holds, oldest first.
func since(mark: int) -> Array[String]:
	var wanted: int = clampi(started_count - mark, 0, started.size())
	var found: Array[String] = []
	found.assign(started.slice(started.size() - wanted))
	return found


## How many cues started after `mark` have already dropped off the log.
func missed_since(mark: int) -> int:
	return maxi(started_count - mark - started.size(), 0)


## Whether the line showing `kind` has a cue up.
func is_cued(kind: String) -> bool:
	return seconds_left.get(kind, 0.0) > 0.0


## The cue words on the line showing `kind`, or "" when none is up.
func text_of(kind: String) -> String:
	return texts.get(kind, "") if is_cued(kind) else ""


func _start(kind: String, words: String, seconds: float = -1.0) -> void:
	texts[kind] = words
	seconds_left[kind] = seconds if seconds > 0.0 else look.cue_seconds
	started.append("%s: %s" % [kind, words])
	started_count += 1
	while started.size() > look.max_logged:
		started.remove_at(0)


func _held_words(messages: HoldMessages) -> String:
	var key: String = {
		HoldMessages.REASON_PICKED_UP: "picked_up_text",
		HoldMessages.REASON_SLOTTED: "slotted_text",
		HoldMessages.REASON_REPLACED: "replaced_text",
		HoldMessages.REASON_DUMPED: "dumped_text",
	}.get(messages.reason, "picked_up_text")
	# Part ids read as names ("needle_gun" as "Needle Gun"), as the Held read-out shows them.
	return look.texts[key].replace("{part}", messages.part.capitalize()) \
		.replace("{old}", messages.old_part.capitalize())
