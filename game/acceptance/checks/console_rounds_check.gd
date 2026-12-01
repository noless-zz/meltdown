extends RefCounted

## The `console_rounds` check (#1686, CMB-1, SLV-1, GFX-2, DEV-6, decision
## record 0005), lane-c's file under `acceptance/checks/`. In
## `suites/m6/look.json`:
##
##     {"id": "console_rounds", "replay": "res://acceptance/replays/secondary_empty.replay",
##      "checks": ["final_hash", "console_rounds", "no_script_errors"], ...}
##
## The replay is the m2 `secondary_empty` step's: the bot holds the secondary
## trigger until every secondary slot with rounds has none left. The console's
## read-outs are fed by the scene's own frames (`CombatWiring.update`); the
## check fails unless they were, and unless every such slot, which the core
## holds at 0 rounds, draws its weapon's icon with "0" beside it in the empty
## colour and no fire mark. It reads after the flight and changes nothing, so
## the simulation never notices (the step's `final_hash`).

const CHECK: String = "console_rounds"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var comfort: ComfortWiring = runner.main.get("comfort") as ComfortWiring
	var session: LocalSession = runner.main.get("session") as LocalSession
	if comfort == null or comfort.cockpit_frame == null or session == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no cockpit frame or no session"]
	return judge(ConsoleReadouts.of_frame(comfort.cockpit_frame), session.current_ship(), measurements)


## The verdict for `console` after a flight that left `ship` as it is.
static func judge(console: ConsoleReadouts, ship: ShipState, measurements: Dictionary) -> Array:
	if console == null:
		return [AcceptanceReport.RESULT_FAIL, "the cockpit in force has no console read-outs"]
	measurements["frames_shown_in_flight"] = console.updates
	if console.updates == 0:
		return [AcceptanceReport.RESULT_FAIL, "the scene's frames never fed the console's read-outs"]
	var checked: int = 0
	for slot: int in ship.secondary_slots.size():
		var weapon: WeaponDef = ship.secondary_slots[slot]
		if weapon == null or not weapon.uses_ammo():
			continue
		var readout: CockpitReadout = console.readout_showing(CockpitReadout.SECONDARY, slot + 1)
		if readout == null:
			return [AcceptanceReport.RESULT_FAIL, "no read-out shows secondary %d" % (slot + 1)]
		var face: ConsoleFace = console.faces.get(readout.id)
		var view: ConsoleFaceView = console.face_view(console.readouts.find(readout))
		var labels: Array[Label3D] = view.count_labels()
		measurements["secondary%d" % (slot + 1)] = {"core_rounds": ship.secondary.ammo[slot],
			"start_rounds": weapon.ammo_start, "drawn": face.counts() if face != null else [],
			"mark": face.mark if face != null else false}
		if weapon.ammo_start <= 0 or ship.secondary.ammo[slot] != 0:
			return [AcceptanceReport.RESULT_FAIL, "secondary %d did not fire from %d rounds down to 0; %d left"
				% [slot + 1, weapon.ammo_start, ship.secondary.ammo[slot]]]
		if face == null or face.counts() != ["0"] or labels.size() != 1 or labels[0].text != "0":
			return [AcceptanceReport.RESULT_FAIL, "%s draws %s with the core at 0 rounds"
				% [readout.id, face.counts() if face != null else []]]
		if face.mark or labels[0].modulate != console.look.empty_rounds_color or face.icon_keys().is_empty():
			return [AcceptanceReport.RESULT_FAIL, "%s at 0 rounds is not the empty look" % readout.id]
		checked += 1
	if checked == 0:
		return [AcceptanceReport.RESULT_FAIL, "the ship carries no secondary that uses rounds"]
	return [AcceptanceReport.RESULT_PASS, "%d secondary slot(s) fired empty; the console draws 0 in the empty look" % checked]
