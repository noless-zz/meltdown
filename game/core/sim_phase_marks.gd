class_name SimPhaseMarks
extends RefCounted

## Where `Sim.step` is in its tick, for a profiler outside the simulation
## (#1855, PRF-1, PRF-2): the stress scene's CPU time is reported per part,
## and the simulation tick and the robots' thinking are two of the parts.
##
## This base class does nothing, and `Sim` holds none unless one is given, so
## core still reads no clock (ARC-1): an acceptance sampler subclasses it and
## reads the clock itself. The marks change no state and are not hashed, so a
## replay gives the same hash with or without them (ARC-2).

enum Phase { TICK, ROBOTS }


## `phase` starts now.
func begin(_phase: Phase) -> void:
	pass


## `phase` ends now.
func end(_phase: Phase) -> void:
	pass
