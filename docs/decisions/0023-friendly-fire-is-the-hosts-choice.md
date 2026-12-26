# 0023 Friendly fire is off unless the host turns it on

Date: 2026-12-25. From the owner's playtest of 19 December: friendly fire is off and should be
a choice the team can make. Recorded by the Builder run for #2744 (MP-1, MP-2, MP-11, CMB-1).
The rule in the simulation is #2932.

## Decision

1. **Off by default.** Every new lobby opens with friendly fire off, and nothing remembers an
   earlier lobby's choice. A level flown alone or on a dedicated server never has it.
2. **The host chooses, in the lobby.** Every player's lobby shows how it is set. A change does
   not take back anyone's ready mark.
3. **One choice for the whole run.** It travels with the launch and holds for every level, also
   for a player who drops out and rejoins. It cannot be changed once the run has started.
4. **Being destroyed by a teammate changes nothing else.** The pod, its tow to the repair point,
   the banking and the escape go as after any other loss. Nobody is blamed, scored or punished.
5. **How hard it hits is data:** `damage_factor` in `data/coop/friendly_fire.json`, 1.0 to start.

## Why

A family game should not start with players able to hurt each other by accident, so it is off
until someone asks for it. The host already owns the launch, and one switch cannot be set two
ways. A loss that worked differently after a teammate's shot would need its own rules in the
pods, the banking and the end screens, for a case the team chose to allow.

## Not decided here

A setting per player, a vote, or a change between two levels. The owner can ask for any of them.
