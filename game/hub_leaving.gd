class_name HubLeaving
extends RefCounted

## What leaving the base for the mine saves, discards and starts (#1093, RUN-1,
## RUN-8), split from `HubWiring` (#3377): a launch, or flying the suspended run
## on. The fades are `HubLaunch`'s. It changes the profile, the fitting, the run
## and its save, and nothing of the simulation (MP-2).


## The launch row: saves, discards a waiting run, starts a new run after a
## suspend, and closes; the caller flies the run's current level.
static func launch(hub: HubWiringBase) -> void:
	hub.save_profile()
	hub.save_fitting()
	if hub.level_start != null and hub.level_start.coop != null:
		hub.close()  # The co-op level is no level of the run: the run waits as it is.
		print("%s launching a co-op level from the hub" % HubWiringBase.LOG_PREFIX)
		return
	if hub.run.saves != null and hub.run.saves.has_save():
		print("%s a new run scraps the suspended one" % HubWiringBase.LOG_PREFIX)
		if not hub.run.saves.discard():
			print("%s %s" % [HubWiringBase.LOG_PREFIX, hub.run.saves.message])
	HubLaunch.start_run(hub.run, hub.text.model.first_mine if hub.text != null else null)  # Through the door's first mine (#1920).
	if hub.level_start != null:
		hub.level_start.source = hub.run.level_source()
	hub.close()
	print("%s launching from the hub" % HubWiringBase.LOG_PREFIX)


## The resume row: takes the waiting save and rebuilds the run on it. True,
## with the hub closed, when the caller should fly the run's level; false,
## with one logged line, the save discarded and the hub open, otherwise.
static func resume(hub: HubWiringBase) -> bool:
	var saves: RunSaveStore = hub.run.saves if hub.run != null else null
	var saved: RunSave = saves.take() if saves != null else null
	if saved == null or not hub.run.resume(saved):
		var reason: String = "no save store" if saves == null else (saves.message if saved == null else hub.run.error)
		print("%s the suspended run cannot resume, discarding it: %s" % [HubWiringBase.LOG_PREFIX, reason])
		if saves != null:
			saves.discard()
		if hub.text != null:
			hub.text.model.set_waiting(null)
			hub.text.move(0)
		return false
	hub.save_profile()
	hub.save_fitting()
	if hub.level_start != null:
		hub.level_start.source = hub.run.level_source()
	hub.close()
	hub.launching.left()
	return true
