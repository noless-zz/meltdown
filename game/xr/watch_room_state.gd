class_name WatchRoomState
extends RefCounted

## What the control room (`WatchRoom`, #3197, MP-1) says beside its screen, as
## plain values its owner fills in each frame. The room knows no session and no
## ship: who is watched and what is left is decided where the game is read (MP-2).

## No meltdown runs, so no time is shown.
const NO_MELTDOWN: float = -1.0

## The pilot watched, counted from the host's 1 as in the lobby.
var pilot_number: int = 1
## What is left of the watched ship's hull and shield, 0..1.
var hull: float = 1.0
var shield: float = 1.0
## Seconds left in the meltdown, or `NO_MELTDOWN`.
var seconds_left: float = NO_MELTDOWN
## Ships still flying in the mine, the watched one included: the ones the pilot
## can choose from.
var ships_left: int = 1
## The view shown, one of `WatchRoomLook.VIEWS`; another reads as no name.
var view: String = ""
