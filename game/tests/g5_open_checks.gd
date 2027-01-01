extends RefCounted

## Every headset check asked for by milestone M5, by source, for
## `test_g5_checklist_coverage.gd` (#2389, split from it in #3300; DEV-6, DEV-7).
## Each maps to the step of `g5.json` that covers it, or to "dropped: <reason>".
## The first table is the Duet team's, by issue and pull request, up to 18 Dec; the
## second is by pull request, from the "Needs a headset check" part of each one of
## M5 merged from 18 Dec to 1 Jan, up to #3394 (#3300, #3375), and of #3124, an M6 one that
## needs two headsets. The next list goes on from there.

const DROPPED: String = "dropped: "

## Every issue of milestone M5 up to 18 Dec but the gate and its checklist.
const M5_ISSUES: Array[int] = [2286, 2287, 2288, 2289, 2290, 2291, 2292, 2293, 2294, 2295, 2296, 2297,
	2298, 2299, 2300, 2301, 2302, 2303, 2304, 2305, 2306, 2307, 2308, 2309, 2310, 2311, 2350]

const M5_CHECKS: Dictionary[String, String] = {
	"#2297 / #2381: the station reads at a glance": "station_reads",
	"#2297 / #2381: the letter pad is easy to hit, its rows easy to reach": "letter_pad",
	"#2702: the room code is colours with symbols on the pad and in the lobby, with a tile for each slot (guns, ready, link)": "code_join",
	"#2296 / #2327: lobby with players, ready marks and one launch": "lobby_ready",
	"#2382: two headsets on one Wi-Fi: one hosts, the other lists it, joins, marks ready": "local_join",
	"#2293 / #2322: the Quest hears hosts on the local network (multicast lock open question)":
		"local_join",
	"#2388: a player on another network types the code, gets in, both fly and hear each other": "code_join",
	"#2294 / #2319: the server hands out a code and finds the room by it": "code_join",
	"#2295 / #2342: the relay carries the game when headsets cannot reach each other": "code_join",
	"#2292 / #2317: the dedicated server (the room server on the VM) hosts the room": "code_join",
	"#2385: the G5 two-headset session is the real check of flying from the base": "launch_together",
	"#2306 / #2343: other ships move smoothly at 150 ms, heads turn the right way": "other_ships",
	"#2305 / #2341: head directions reach the others (seen once #2306 draws them)": "other_ships",
	"#2742 / #2922: other ships' engines and wall hits sound from their ships, fading with distance": "other_ships",
	"#2291 / #2337: the feel of prediction in the headset": "own_ship_feel",
	"#2307 / #2335: each player keeps their own preset, judged in the G5 session": "own_comfort",
	"#2361: both grips talk, the microphone is asked for once, the ship does not roll or lift": "voice_mic",
	"#2309 / #2338 / #2340: the Opus voice codec runs on the Quest": "voice_mic",
	"#2310 / #2346 / #2353 / #2361: voices clear and from the right ship": "voice_heard",
	"#2310: a per-player mute": "voice_mute",
	"#2289 / #2320: a run is won when one ship escapes": "level_end",
	"#2302 / #2331: crew and unlocks saved to every player's profile": "level_end",
	"#2299 / #2332: salvage comes from one pool, banked by every pilot": "level_end",
	"#2387: the level end banks each pilot's share and opens the base": "level_end",
	"#2304 / #2347 / #2387: host lost: pilots home with the reason, nothing banked": "host_lost",
	"#2287 / #2350 / #2352: the hosting run shows the host under 370 kbps": "device_run_m5",
	"#2311 / #2348: m5 suite, a hosting headset meets PRF-9": "device_run_m5",
	"#2306 / #2356: the m5 screenshots show three other ships with crew marks": "device_run_m5",
	"#2392: the m5 coop_pods screenshots show the pod and the repair ring": "device_run_m5",
	"#2286 / #2323 / #2348: the 30-minute soak at 150 ms and 2% loss": "coop_soak",
	"#2312: two headsets at home plus one remote finish a run with voice": "gate_run",
	"#2288 / #2318: robots scale with players": DROPPED + "the pull request found nothing to check",
	"#2290 / #2326: rollback": DROPPED + "nothing in the game uses it yet (the pull request)",
	"#2298 / #2329 / #2391 / #2413: the shaft is picked, the run goes on deeper": "shaft_vote",
	"#2700 / #2887: any player may pick the shaft": "shaft_vote",
	"#2300 / #2333 / #2392: a destroyed ship leaves a pod to tow, easy to find": "escape_pod",
	"#2301 / #2334 / #2392: a towed pod is restored at the repair point, towing feels clear": "escape_pod",
	"#2303 / #2339 / #2393: rejoin within five minutes, easy to find": "rejoin",
	"#2308 / #2336 / #2394: the headset-off overlay is calm, the others see who is away": "headset_off",
}

## By pull request, merged from 18 Dec to 1 Jan (#3300, #3375).
const PULL_CHECKS: Dictionary[String, String] = {
	"#2922: a teammate's engine, boost and wall hits come from their ship": "other_ships",
	"#2941: ships bump, gently and hard; both feel it": "own_ship_feel",
	"#2943: a local game is listed once, goes and comes back": "local_join",
	"#2944: slot tiles, the code as colours, joining with it": "code_join",
	"#2945 / #3015: the joiner's Wi-Fi off for one to four seconds": "wifi_cut",
	"#2986: the host's Wi-Fi off for two seconds, the joiner reads the sign": "wifi_cut",
	"#3070: a Wi-Fi cut in a game joined by room code": "wifi_cut",
	"#3191: the own ship does not jump after a cut": "wifi_cut",
	"#3145: signs readable with the host's Wi-Fi off in a meltdown": "wifi_cut",
	"#3145: nothing tells a pilot who is out to escape": "watch_teammate",
	"#2967: the host flies on without a joiner who dropped": "rejoin",
	"#2970: no jerk when pushing against each other from two homes": "own_ship_feel",
	"#2984: a teammate is where you hit them, no jitter side by side": "own_ship_feel",
	"#2980: every robot destroyed and every hit is shown over a slow link": "own_ship_feel",
	"#3126: smooth picture with a player on another network": "own_ship_feel",
	"#2972: both panels say who picked; the still panel is comfortable": "shaft_vote",
	"#3012: the riskiest shaft has clearly more robots": "level_end",
	"#3088: more robots with two than alone, still winnable": "level_end",
	"#3016: hosting again gives other mines": "friendly_fire",
	"#3018 / #3120: each pilot's haul on the escape screen, all rows readable": "escape_together",
	"#3033: Wide Radar and look-aim work on preset 3": "own_comfort",
	"#3050: the pilot's own Surveyor draws the map": "own_comfort",
	"#3306: the pilot's own Cargo Riggers give a second slot": "own_comfort",
	"#3034 / #3120: a host lost twice reads that the team flies on, and does": "level_end",
	"#3043: Co-op found at a glance beside the hangar door, hop, rows": "station_reads",
	"#3045: a pilot out first knows it": "watch_teammate",
	"#3054: a joiner leaves from the menu and rejoins": "leave_and_rejoin",
	"#3054 / #3227: the menu, with Return to base, on the lost screen":
		DROPPED + "G6 asks for it in return_to_base, and leave_and_rejoin for the same row in a co-op level",
	"#3055: the run is longer after the host's finished runs": "shaft_vote",
	"#3056: nobody is pushed at the start, each sees the others": "launch_together",
	"#3059: who is waited for is read at the launch": "launch_together",
	"#3061: the Mine page has only Back and Return to base": "leave_and_rejoin",
	"#3066: a launch by room code, both fly": "code_join",
	"#3071: the Logbook counts the run on both headsets": "level_end",
	"#3073: pod and line follow smoothly, also in a turn": "escape_pod",
	"#3139: loss, pod, tow and repair sound once each": "escape_pod",
	"#3079: the lost level's list is the team's and says return to base": "level_end",
	"#3083: Rejoin on the level the team has gone on to, also by room code": "rejoin",
	"#3083: Rejoin is gone after five minutes":
		DROPPED + "five minutes of waiting for one line; test_coop_rejoin_gone holds it",
	"#3092: friendly fire on and off, one sound, the tile": "friendly_fire",
	"#3323: the diamond stands on a teammate with friendly fire on": "friendly_fire",
	"#3096: the end screens come without a hitch": "level_end",
	"#3121: smooth after waiting for a slow headset, the ship still meanwhile": "launch_together",
	"#3121: the host's headset hangs for a second or two":
		DROPPED + "nobody can bring it about by hand; its tests slow the host down",
	"#3135: a joiner goes home at the shaft choice and rejoins, before and after the pick": "leave_and_rejoin",
	"#3135: the host goes home at the shaft choice": "host_lost",
	"#3138: mute from the menu, also on the next level": "voice_mute",
	"#3169 / #3175: votes, seconds left, the draw, P2; one vote and 10 seconds": "shaft_vote",
	"#3185: the escape screen says what the press does": DROPPED + "G6 asks for the same words in suspend_resume",
	"#3189 / #3219: one presses and one waits; who is waited for": "escape_together",
	"#3214 / #3227: the control room, its words and the three views": "watch_teammate",
	"#3241: the mine heard from the watched ship": "watch_teammate",
	"#3234: what watching costs": "device_run_m5",
	"#3278: voice both ways on level 1": "voice_mic",
	"#3278: voice on level 2 and after recording a remark": "voice_heard",
	"#3287: the talk sign, also with the gripped controls": "voice_mic",
	"#3287: the lobby's microphone row": "lobby_ready",
	"#3312: who is talking, near and over 120 m apart": "voice_heard",
	"#3281 / #3286: the host stops at the shaft choice, both are home and know why": "keep_run",
	"#3285 / #3238: the kept run is read by all and launched again": "keep_run",
	"#3285: the two small tiles beside a room code": "code_join",
	"#3322 / #3316: visiting by the dock hatch on presets 1 and 3 or 4": "base_visit",
	"#3328: who the other pilot is, where they look and point, standing close": "base_visit",
	"#3347: the last line of each tile on the Co-op board is read from its place": "base_visit",
	"#3353: talking from two bases, from one, and on after the launch": "base_talk",
	"#3368: what goes where is read at the terminal, and approving feels safe": "base_transfer",
	"#3368: numbers and rank marks are large enough, and there is room to walk past": "base_transfer",
	"#3389: a miner handed over sits in the other tavern; the dark moment is comfortable": "base_transfer",
	"#3124: one shoots at once, the other waits nearer: the robots answer the shooter": "launch_together",
	"#3348: a pilot who is out is clear over the engine and the fight, and not too loud": "voice_heard",
	"#3358: the Coldfire Nozzle on the joiner's ship, Wi-Fi off for three seconds": "wifi_cut",
	"#3361: back to the words and to the screen again without a flash of an empty mine": "watch_teammate",
	"#3361: the controllers look the same in the control room": "watch_teammate",
	"#3361: what drawing no mine behind the control room gains": "device_run_m5",
	"#3327: the team leaves from the host's base": "launch_together",
}

## The pull requests of the same days that ask for nothing in a headset: their text says
## "None" or "Nothing", or names no check, or leaves it to a part listed above. From #3330
## on also those of other milestones, so that every one merged since is on a list.
const PULLS_WITHOUT_A_CHECK: Array[int] = [
	2704, 2737, 2767, 2799, 2887, 2942, 2948, 2949, 2953, 2966, 2975, 2977, 2982, 2990, 3036,
	3049, 3057, 3062, 3063, 3067, 3069, 3082, 3091, 3127, 3133, 3134, 3143, 3144, 3149, 3177,
	3179, 3180, 3184, 3187, 3190, 3215, 3220, 3223, 3226, 3231, 3239, 3259, 3260, 3264, 3265,
	3266, 3273, 3276, 3307, 3310, 3311, 3315, 3317, 3320, 3326,
	3330, 3346, 3351, 3352, 3356, 3360, 3364, 3365, 3370, 3388, 3390, 3394,
]
