# Device acceptance on the headset

`tools/device_acceptance.ps1` runs an acceptance suite on the Quest 3 attached to the
owner's `quest-pc` runner (#154, DEV-6, decision record 0005). The workflow
`.github/workflows/device-acceptance.yml` calls it by hand and once a week. By hand:

```powershell
powershell -ExecutionPolicy Bypass -File tools\device_acceptance.ps1 -Suite m1
```

## When the full run happens

The full run is long, so it runs **once a week**, in the night before Saturday (03:23 in
Israel in winter, cron `23 1 * * 6`), and **before a gate is closed**, not every night
(#2754, decision record 0018, which amends point 5 of record 0005). The suite it runs keeps
its name `nightly`, so scripts and old reports still match.

Between those runs, a single fix that needs the headset names its own steps with `-Steps`
(next section), for example:

```powershell
powershell -ExecutionPolicy Bypass -File tools\device_acceptance.ps1 -Steps wall_centres
```

and otherwise waits for the next weekly or gate run. Nobody asks the owner for a full run
because something merged. `tools/check_device_workflow.sh` fails if the schedule goes back
to every night.

## Only some steps

`-Steps` runs only the steps named, by their `id` in the suite files, in suite order (#1937).
They are looked up in `-Suite`, or in `all` without it:

```powershell
powershell -ExecutionPolicy Bypass -File tools\device_acceptance.ps1 -Steps steep_view_frames
powershell -ExecutionPolicy Bypass -File tools\device_acceptance.ps1 -Suite m6 -Steps base_layout_frames,tavern_crowd_frames
```

The names go to the game as the intent extra `meltdown_acceptance_steps` (on the desktop,
`--acceptance-steps=a,b`). A name in none of those suites fails the run before anything is
installed or started, and the game refuses it too. The wait counts only the named steps, and the
summary table and the reports show only them.

A named step starts as it does in the full suite: its own preset, level, run or seed and
replay, with the scene put back after the step before. Steps that name no replay, level,
run or seed look at whatever scene the runner holds, so in a full suite they can see what
an earlier step left. Run alone they see the scene as the game started it: m1's
`refresh_rate`, `view_not_flat`, `no_stale_overlay`, `eyes_same_frame` and
`view_not_magnified`; m6's `map_places`, `ship_model`, `checklist`, `control_labels_clear`
and `controller_labels`. `no_stale_overlay` exists to catch what earlier steps left, so
alone it proves little.

## Recording the headset, a clip per failed step

`-Record` records the headset with scrcpy while the suite runs and, at the end, cuts one clip
per step that needs looking at, so a failure can be opened without the whole run's video
(#1848). A two-hour `nightly` run with scrcpy's defaults made a single 7.1 GB file.

```powershell
powershell -ExecutionPolicy Bypass -File tools\device_acceptance.ps1 -Suite nightly -Record
```

- **Programs.** It needs [scrcpy](https://github.com/Genymobile/scrcpy) on the PATH, and
  [ffmpeg](https://ffmpeg.org) for the clips. It installs nothing. Without scrcpy the run stops
  before installing anything and says so. Without ffmpeg it warns and keeps the whole video and
  its step list. `MELTDOWN_SCRCPY` and `MELTDOWN_FFMPEG` can name programs that are not on the PATH.
- **Settings** are data in `tools/acceptance_record.json`: scrcpy's bitrate and size (`-b 4M -m
  1920`), 5 s of padding before and after each step, and any extra scrcpy arguments. At 4 Mbit/s
  a minute of video is about 30 MB, so a step's clip stays under 400 MB unless the step runs for
  more than about 13 minutes. scrcpy's window stays open, so the headset can be watched as before.
- **Clips** go in `clips/` beside the report, named `<suite>-<nn>-<step>-<RESULT>.mkv`, for example
  `m1-02-view_not_flat-FAIL.mkv`. `RESULT` is `FAIL`, `TIMEOUT` (the step timed out) or `RUNNING`
  (it was still running when the run ended). The cut points are the step start and end lines the
  progress output prints, which are known to within a poll (5 s). The cuts copy the video without
  re-encoding, so a clip begins at the keyframe before its start and may begin a few seconds early.
- `-KeepPassing` cuts a clip for every step, including passing and skipped steps. `-KeepFull` keeps the
  whole video, `recording.mkv`. Otherwise it is deleted after cutting, unless a cut failed. With
  no failed step and neither switch, only `recording-steps.csv` is left: every step with its start
  and end in the video's seconds.
- **The report says it was recorded.** Recording may cost frame time (#1847, #1855). The summary
  says the run was recorded. `result.json` gets `recorded: true` and the clip paths. Each step with
  frame times is marked `recorded` in the table and in its report. Each failed step's table cell
  ends with its clip's path.

## What the headset needs for an unattended run

The PC side, keeping the `quest-pc` runner online after restarts and checking what the
simulator job needs, is in `docs/quest-pc-runner.md`.

The weekly scheduled run starts at about 03:23 on Saturday with nobody wearing the headset. It can only run the
game if the headset is:

- **On its charger and connected** by USB (or ADB over Wi-Fi), with USB debugging allowed
  for the PC.
- **Left unlocked.** The script wakes the display, keeps it on while plugged in and covers
  the proximity sensor, but it cannot get past a lock screen. With a lock pattern or PIN
  set, every unattended run skips.

When the headset is locked or asleep, the run **skips** (exit 0, `status: skipped`) and says
"put the headset on and unlock it". It also skips when the game never reaches the
foreground and no step starts within `-ForegroundGraceSeconds` (60 s): that is a lock screen
the system flags do not report, or a system dialog in front of the game. A skip is never a
failure, so the scheduled run does not open a `playtest` issue for it.

## Waiting for you to unlock the headset

When you are there but the headset may have locked, `-UnlockWaitSeconds` makes the run wait for
you instead of skipping (#2858):

```powershell
powershell -ExecutionPolicy Bypass -File tools\device_acceptance.ps1 -Suite m1 -UnlockWaitSeconds 600
```

- **A number of seconds** waits that long. **`0`, the default, does not wait**, so the weekly run
  and every other unattended run still skip at once and never hang. **A negative value** (`-1`)
  waits with no limit; Ctrl+C stops it.
- When the headset is locked or asleep at the check before the game starts, the script rings the
  console's bell, prints "Put the headset on and unlock it" and looks again every `-PollSeconds`
  (5 s). Once it is unlocked it looks a second time, because the headset can lock again at once,
  and then goes on. A headset that drops off adb while it sleeps counts as not unlocked yet.
- If the time runs out, the run skips as above and the reason says how long it waited.
- The wait covers only that check. A lock the system flags do not report still skips the run
  after `-ForegroundGraceSeconds`.

`tools\foveation_sweep.ps1` takes the same flag and hands it to every setting's run.
`tools/check_device_workflow.sh` fails if the workflow passes anything but 0.

## What the report holds

In the `device-acceptance-headset` artifact:

- `result.json` and one `<suite>.json` per suite.
- `device.log`: the whole device log, streamed from just before the game starts, with the
  log buffer raised to 16 MB first, so the engine banner and `Meltdown: refresh rate ...`
  are in it.
- `screenshots/`: taken while the suite runs, on each `Meltdown: acceptance: step` line and
  every 5 s, never after the exit line. A file named `...-background.png` was taken while
  the game was not the foreground app. The summary warns when no screenshot shows the game.
- `pictures/<folder>/`: the `.png` files the steps saved in the game's storage
  (`files/acceptance/<folder>/`, such as the `wall_centres` pictures), with the same names
  (#2533). The table names each step's pictures in its row; the summary says how many were
  copied and names any that no step id starts. A run whose steps saved none has no
  `pictures/` folder, and a picture that cannot be copied is a warning, not a failure.

## The install

The script first reads only the release's `.sha256` and compares it with the checksum of the
`base.apk` the headset holds (`pm path`, then `sha256sum` on the headset). When they match it
prints `Headset <serial> already has this build (checksum ... matches); skipping download and
install.` and goes straight to the suite (#1437). A missing package, a failed adb call or an
unreadable answer installs as before: it never skips on doubt. `-Force` (or
`MELTDOWN_FORCE_INSTALL=1`) installs anyway. Downloads are kept, one per checksum, in
`meltdown-apk-cache` under the temp folder, so a rerun after a failed install does not download
again; older builds there are deleted.

Before installing, the script waits up to `-DeviceWaitSeconds` (20 s) for the headset to
answer on adb. An install that fails with no reason, or with the headset `not found` or
`offline`, waits for it again and retries without streaming, at most twice (#589). A
headset that stays gone fails the run with "the headset dropped off USB for a moment".

## Choosing the headset

With one headset listed, that one is used. With more, the script takes `-Serial`, else
`ANDROID_SERIAL`, and skips if the named one is not listed. With neither, and the same
headset (same `ro.serialno`) on the cable and on ADB over Wi-Fi, it uses Wi-Fi and says so:
a USB reset then does not cut the run (#1436). Different headsets: the first one, said in
the output.

## When adb drops during a run

An adb command that cannot reach the headset is not a crash (#1436). When a log poll or the
`pidof` check fails and the headset does not answer `adb shell true`, the script prints
`the connection to the headset dropped at HH:MM:SS` and waits up to `-ReconnectSeconds`
(300 s) for the same headset on any of its serials (cable or Wi-Fi). When it is back it
prints `the headset is back at HH:MM:SS` and goes on until the exit line or `-TimeoutSeconds`.
The headset keeps its log buffer through a USB reset, so the end of `device.log` is filled
from it after the stream that the drop cut.

If the headset never comes back, the run fails with "the connection to the headset dropped
at HH:MM:SS", not with a step verdict from a partial log.

Before the start the script clears the game's report folder (`run-as` on the debug build,
`files/acceptance`). At the end it copies every `.json` there into `from-headset/` in the
artifact and adds any suite the log did not hold to the table; `acceptance_exit.json`
(#1444) stands in for a missing exit line. With no exit line and no exit file, the rows of
the suite that was running come from the `Meltdown: acceptance: step` lines, and the reason
says the table is partial.

## How long the run waits

Without `-TimeoutSeconds` (or with 0), the script works out how long to wait for the exit line
from the suites asked for (#1504): the sum of every step's time limit by the #1444 rule
(`game/acceptance/acceptance_time_limit.gd`: the step's own `time_limit_seconds`, else the
suite default plus the step's waits and its replays' flight at 72 Hz), plus a margin of 300 s
set once in `tools/acceptance_wait.ps1`. The suite files are read from the checkout the
script runs in. It prints `Waiting up to N s for the exit line: ...` with the sum. The game
fails a stuck step at its limit, so the run normally ends long before the wait; the wait only
matters when the game stops answering. A fixed 900 s cut the 27 November `nightly` run off in
m3. `-TimeoutSeconds` with any other value is used as given.

`tools/simulator_acceptance.ps1` waits the same way (#1517), reading the suites under its
`-ProjectDir`. The workflow passes no `-TimeoutSeconds` to either script, and
`tools/check_device_workflow.sh` fails if it does again. Behind the scripts' own wait stands
each job's `timeout-minutes`, the owner's numbers: 300 for `nightly` (the scheduled run) and
`all`, 60 for `soak`, 30 for one suite. Where a script's wait is longer than its job's limit,
the job's limit ends a run that has stopped answering first.

The progress lines (#1438) match what each poll reads against what earlier polls read, so a
headset log buffer that dropped its oldest lines between two polls no longer hides the steps
that ended in between (#1504).

A step passes when one of its checks passes and none fails, so a check that could not run there
(such as `rock_soften` with nothing drawn) is named beside the pass (#2650). The step's log line,
its progress line and its table cell read `pass (skipped: rock_soften)`, its entry in the JSON
report lists the names under `skipped_checks`, and the totals count such steps apart: `108 passed,
3 of them with a check skipped`. The results and exit codes are unchanged, and a report from an
older build, which lacks the field, reads as a plain pass.

## The simulator job: one folder, its media and its log

The workflow's two jobs run one after the other on the same runner and **share one checkout
folder**. The headset job installs a finished build, so it checks out without Git LFS and leaves
the sounds and pictures as pointer files of about 130 bytes. The simulator job's checkout then
fetches the objects, but git sees unchanged files and leaves the pointers. The run of 26 December
flew all seven suites that way (#3158). What follows from it:

- `tools/simulator_acceptance.ps1` runs `git lfs checkout` before the import, and `git lfs pull` if
  that leaves a pointer. So a run by hand in a folder cloned without LFS works too.
- If a media file under `-ProjectDir` is still a pointer after that, the run **fails** without starting the
  game. The reason says how many are and names the first. The PC then needs `git lfs` installed,
  or the network.
- Whatever one job leaves in the folder, the other finds. A new step that needs real media must
  put them in place itself and not count on the checkout.

The script reads the game's log line by line and keeps only the reports and the exit line. A log
over 50 MB (`-LargeLogMegabytes`) is named in the reason with its size and its most frequent error
line, whether the run passed or failed: such a log means something fails every frame.

## Unattended runs and the controllers

A scheduled workflow run, `-Suite nightly` or `-Unattended` starts the game with the intent
extra `meltdown_unattended=1`. Nobody wears the headset then and the controllers sleep, so
`m0/controllers_bound` reports **skipped** ("the left controller is not tracked; ...:
unattended run, the headset is not worn") instead of failed, as a locked headset skips. An
attended run still fails it, and tracked controllers with a missing binding fail either way.

## The USB reset about 60 s after the start

Three owner runs on 25 and 26 November lost adb about 60 s after `am start`: 22:50:55 to
22:51:54, 16:08:00 to 16:09:00 and 16:15:2x to 16:16:23. What the log shows each time:

- `[Highwind]: highwind.dap.usb: USB setup has been running for Ns`, every 10 s from the
  start, then `UsbDeviceManager: Setting USB config to` with `setUsbConfig(4294967297)` and
  `init: service xrspd requested start`. The battery level (2 and 96 percent) and the Meta
  Quest Developer Hub (closed in the third run) made no difference.
- A suite that ends before 60 s (`m2` on 25 November, 55 s) is not affected.
- Each run stopped at exactly 7 screenshots, which fits a fixed time rather than one step.

**Cause not found** from these logs. Highwind appears to be the headset's Quest Link side,
and the `USB setup has been running` lines suggest it keeps trying to set up a Link
connection over the cable and gives up by resetting USB, which drops adb. Things to try, one
at a time, each with a scheduled or hand-started run:

1. On the headset, Settings > System > Quest Link: turn Quest Link off for the run. On the
   PC, quit the Meta Quest Link app, so nothing answers a Link request over the cable.
2. Use ADB over Wi-Fi and pass its address with `-Serial` (or leave both connected: the
   script prefers Wi-Fi for the same headset), so a USB reset does not cut adb at all.
3. Stop screen recording or casting over USB during the run.

The script now waits out the reset either way, so a run that loses adb for a moment still
finishes with the full table.

## The foveation sweep

Which foveation setting the Quest 3 can use (#734) takes one device run per setting. One
command runs them all in one sitting and puts the answers in one table (#1524):

```powershell
powershell -ExecutionPolicy Bypass -File tools\foveation_sweep.ps1
```

Leave the headset on its charger, unlocked, as for an unattended run. The sweep runs the
`foveation` suite (`foveation_mode`, then m1's test-tunnel steps `view_not_flat` and
`frame_budget`, with the same checks and limits) once per setting, in order: off; levels 1, 2
and 3 with dynamic off; level 1 with dynamic on. Each run is `tools/device_acceptance.ps1 -Suite foveation -Foveation <level>
-FoveationDynamic on|off`, which passes the setting to the game as the intent extras
`meltdown_foveation` and `meltdown_foveation_dynamic` (#738). Once a fixed level fails
`view_not_flat`, the higher fixed levels are not tried and the sweep goes on to the dynamic
row. Each setting flies about two minutes of steps (60 s of `view_not_flat`, then the
`frame_budget` flight) plus the game's start; a run that stops answering is given up after
the suite's wait, about 11 minutes.

At the end it prints the table and saves it as `build/device-acceptance/foveation/summary.md`:
the setting, the level the game's `MELTDOWN_FOVEATION` lines read back, `view_not_flat` pass or
fail, frame p95 and dropped frames. A run that could not start (no headset, the headset locked)
says so in its row. Each setting's reports, screenshots and device log are in its own folder
next to the summary. `-Serial` picks the headset and `-Force` installs the build again on the
first run. The headset can lock between settings; with `-UnlockWaitSeconds 600` each setting
waits up to 10 minutes for you to unlock it (see "Waiting for you to unlock the headset").

Each `MELTDOWN_FOVEATION` line also says whether the viewport draws with the density map
(`vrs`: `xr` while a level is on, else `off`) and whether subsampled images are on
(`subsampled`, read back; always false at level 0). A level whose `vrs` cannot be set to `xr` is
refused (#2792): the line then reads level 0 and says why in `refused`. The suite's first step,
`foveation_mode`, fails on a refused level, and on any level above 0 in use without `xr`, naming
both values; the sweep still goes on to the next setting. Subsampled images are off in the
project (#2758). The intent extra `meltdown_foveation_subsampled` with `on` turns them on for one
launch; the sweep does not pass it. While a level is on, the render scale stays at 1.0.

The `foveation` suite is marked `by_name_only`, so `all` and `nightly` leave it out. The
default setting is the owner's choice from the table, recorded in a decision record (#734).

## The fixed set of pictures for each build

`game/acceptance/release_pictures.json` names six pictures to compare the look from build to
build: the test tunnel wall, the G2 room wall, the base from the seat, the cockpit, the full
tavern and the shaft panel (#2590). With Godot, Xvfb and Mesa's lavapipe on Linux:

```sh
godot --headless --path game --import
tools/draw_release_pictures.sh build/release-pictures
tools/release_pictures.sh pick build/release-pictures "$(git rev-parse HEAD)" build/pictures
```

This runs the six steps, each in a game of its own, with `--acceptance-pictures-only`: the
flight is flown in full but drawn only for the last second before each picture, since a machine
without a GPU would otherwise run into the steps' time limits. The pictures are named
`<picture>-<short hash>.png`. A step that fails its checks still gives its picture.

`tools/publish_release_pictures.sh` puts a set on the `main-latest` release and on a dated
pre-release, `pictures-<date>`, which keeps every set of that day: one release holds at most
1,000 files. An older build's set never replaces a newer one's on `main-latest`.

The job "Pictures of the build" in `.github/workflows/ci.yml` does all this after the tests on
every push to `main` that changes more than devlog entries. When a picture is missing the job
shows as failed and the run on `main` stays green (the owner's decision on #2590).

On a pull request that changes something in `game/` outside the unit tests (issue #2793), the
job "Pictures of this pull request (draw)" draws the same six from the pull request's code with a
read-only token, and "(publish)", which checks out `main` and runs none of the pull request's
code, checks the files (name, PNG, at most 5 MB), compares each with `main-latest`'s
(`tools/compare_pictures.py`) and posts one comment with only the places that look different;
a later push edits it. The pictures are assets of the prerelease `pr-pictures`, removed 30 days
after their pull request closes. Forks and the Reviewer's batch tests are skipped, and neither
job is required (`tools/pr_release_pictures.sh`).
