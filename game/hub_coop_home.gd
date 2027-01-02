class_name HubCoopHome
extends RefCounted

## The way home from a co-op game (#2297, COOP-5, MP-8), split from `HubWiring`
## (#3377): banking a co-op level's end into this pilot's own profile, leaving the
## game and opening the base with why it ended early. `HubWiring.open_after` asks
## for it. It reads the simulation and changes only the profile (MP-2).

## What the Co-op station tells a pilot whose game ended early (#3208).
var words: CoopHomeWords = CoopHomeWords.new()


## The co-op level's end brings the pilot home (#2297): its escape is banked
## into this pilot's own profile and saved (COOP-5), whether or not the base can
## open (#3102), the game is left and the base opens on the run as it was.
func home(hub: HubWiring, level_start: LevelStart, session: LocalSession) -> bool:
	var flight: CoopFlight = level_start.coop_flown
	bank(hub, level_start, session)
	level_start.coop_flown = null
	var flown: RunWiring = level_start.run
	var back: CoopRejoin = CoopRejoin.after(flight, 0.0)  # Read before the game closes (#2393).
	CoopLobbyReturn.give_up(flight, flight.end_reason)
	if flown == null or not hub.open_for(flown):
		flight.stop()
		return false
	CoopLobbyReturn.arrive(flight, hub.coop, words.key(), back)
	return true


## Banks and counts the co-op level's end in this pilot's own profile (COOP-5, #2997): on the
## way home, and after each escape that goes on to the run's next level
## (#2391). The profile is saved here, once, because the base may not open after it (#3102).
func bank(hub: HubWiringBase, level_start: LevelStart, session: LocalSession) -> void:
	var flight: CoopFlight = level_start.coop_flown
	hub.level_start = level_start
	var flown: RunWiring = level_start.run
	if flown == null or flown.profile == null or flown.roles == null:
		return
	var agreed: Sim = flight.agreed_sim()
	var problem: String = CoopRunStats.end_level(flight, flown, agreed if agreed != null else session.sim)
	if problem != "":
		print("%s co-op banking: %s" % [HubWiringBase.LOG_PREFIX, problem])
	words.follow(flight)  # Before the game closes (#3208).
	hub.run = flown  # A base that never opened knows no run to save yet.
	hub.save_profile()
