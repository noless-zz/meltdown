class_name CoopFeelCheck
extends RefCounted

## Who feels each event, for the co-op flow checker (#2697, MP-1, MP-2). Every
## event a pilot can feel goes, on its own, through `TickFeel`, the calls the
## frame makes after each session advance, with a fresh shake and fresh combat
## cues using the shipped files. Whether any hand pulsed or the cockpit shook
## is what the pilot felt. A pilot must feel an event exactly when it
## happened to their own ship: the host's wall hit is not the joiner's.

## Felt events judged per call, on the own ship and on others each; a flow
## can make hundreds and a few tell the story.
const MOST: int = 24
const FELT_KINDS: Array[int] = [
	SimEvent.Kind.WALL_IMPACT,
	SimEvent.Kind.SHIP_HIT,
	SimEvent.Kind.SALVAGE_COLLECTED,
]


## Judges `events` for the pilot of `own_ship`, whose ship copy is `ship`.
## Returns "checked" (events judged), "own" (of them on the own ship),
## "missed" (why an own event was not felt, or "") and "foreign" (why another
## ship's event was felt, or "").
static func judge(events: Array[SimEvent], own_ship: int, ship: ShipState) -> Dictionary:
	var own_count: int = 0
	var other_count: int = 0
	var missed: String = ""
	var foreign: String = ""
	for event: SimEvent in events:
		if event == null or not FELT_KINDS.has(event.kind):
			continue
		var own: bool = event.ship == own_ship
		if (own_count if own else other_count) >= MOST:
			continue
		if own:
			own_count += 1
		else:
			other_count += 1
		var felt: bool = felt_alone(event, own_ship, ship)
		if own and not felt and missed == "":
			missed = "ship %d did not feel its own %s" % [own_ship, describe(event)]
		elif not own and felt and foreign == "":
			foreign = "ship %d felt ship %d's %s" % [own_ship, event.ship, describe(event)]
	return {"checked": own_count + other_count, "own": own_count, "missed": missed, "foreign": foreign}


## Whether `event` alone, fed the way the frame feeds a tick's events to the
## pilot of `own_ship`, pulses a hand or shakes the cockpit.
static func felt_alone(event: SimEvent, own_ship: int, ship: ShipState) -> bool:
	var combat: CombatWiring = CombatWiring.new()
	combat.hit_haptics.spec = HapticsSpec.load_file()
	var pulses: Array[int] = [0]
	combat.hit_haptics.request_hook = func(_hand: String, _pulse: Dictionary) -> void:
		pulses[0] += 1
	var shaking: HitShakeWiring = HitShakeWiring.new()
	var one: Array[SimEvent] = [event]
	TickFeel.feed(one, ship, own_ship, shaking, combat, false)
	var shook: bool = shaking.hit_shake != null and shaking.hit_shake.strength() > 0.0
	return pulses[0] > 0 or shook


static func describe(event: SimEvent) -> String:
	return "%s (magnitude %.1f)" % [SimEvent.Kind.keys()[event.kind], event.magnitude]
