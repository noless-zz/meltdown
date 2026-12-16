class_name AcceptancePickupCounts
extends RefCounted

## Starts the scene's pickup and rescue read-outs from zero for each step
## (#1861, CRW-1, SLV-1, DEV-6, DEV-8). The views count what they started
## "since they were built" (`PickupMarks`, `MinerLeave`, `ConsoleCues`,
## `StatusPanelTally`), and the acceptance runner keeps one main scene for
## every suite it runs. On the headset's m6 run, `pickup_marks` read
## "2 marks for 1 component" and `console_pickups` "Miner aboard: 1" twice:
## each counted an earlier step's flight of the same replay as well as its
## own. The game drew one mark per pickup and cued each rescue once; the steps
## were reading counts they had not set up.
##
## `begin` runs as every step starts (`AcceptanceRunStep.begin`), so a step
## judges only what its own flight did. It clears acceptance read-outs only:
## the tally's carried and miner counts, which the pilot sees, are left for
## the tally to follow, and nothing in the simulation changes (MP-2).


## Zeroes the read-outs of `main`'s views; a scene without them is left alone.
static func begin(main: Node) -> void:
	if main == null:
		return
	var combat: CombatWiring = main.get("combat") as CombatWiring
	if combat != null:
		if combat.component_view != null:
			restart_marks(combat.component_view.marks)
		if combat.miner_view != null:
			restart_leave(combat.miner_view.leave)
		if combat.robot_brackets != null:
			combat.robot_brackets.reset_counts()  # The bracket counts too (#2446).
		if combat.pickup_brackets != null:
			combat.pickup_brackets.reset_counts()  # And the pickups' (#2448).
		if combat.console_cues != null:
			# A mark, not a clear: the log keeps only its newest cues (#1994).
			combat.console_cues.step_mark = combat.console_cues.started_count
	var panel: StatusPanel = main.get("status_panel") as StatusPanel
	if panel != null and panel.tally_row != null:
		restart_tally(panel.tally_row.tally)


static func restart_marks(marks: PickupMarks) -> void:
	if marks == null:
		return
	marks.started_count = 0
	marks.started_kinds.clear()
	marks.drawn_count = 0
	marks.longest_drawn_seconds = 0.0
	marks.largest_offset_m = 0.0


static func restart_leave(leave: MinerLeave) -> void:
	if leave == null:
		return
	leave.started_count = 0
	leave.longest_drawn_seconds = 0.0
	leave.largest_offset_m = 0.0


static func restart_tally(tally: StatusPanelTally) -> void:
	if tally == null:
		return
	tally.collected_confirmations = 0
	tally.miner_confirmations = 0
