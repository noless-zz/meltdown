# Installing a build on a Quest

## Getting the APK

**Newest build from `main` (no login needed).** Every push to `main` publishes the APK to
the rolling `main-latest` pre-release:

<https://github.com/noless-zz/meltdown/releases/download/main-latest/meltdown-quest-debug.apk>

A checksum sits next to it as `meltdown-quest-debug.apk.sha256`. The desktop client
(`meltdown-desktop.x86_64`) and the dedicated server are published to the same release.

**A pull request build.** Every CI run of the `Quest APK (debug)` job, including runs on
pull requests, uploads an artifact named `meltdown-quest-debug`. Open the run under the
repository's **Actions** tab (or the **Checks** tab of a pull request), scroll to
**Artifacts** and download `meltdown-quest-debug`. You must be signed in to GitHub. Unzip
it to get `meltdown-quest-debug.apk`.

## One-step update

`tools/update_quest.sh` (Linux and macOS) and `tools/update_quest.ps1` (Windows) read the
checksum from the `main-latest` release and skip every headset that already has that build,
saying so. For the others they download the APK once, stop before installing if the checksum
does not match, install with `adb install -r`, and print the commit and build time of the
build. Any doubt about what a headset holds means it is installed. `--force` (`-Force` in
PowerShell, or `MELTDOWN_FORCE_INSTALL=1`) installs on every headset anyway. The download is
kept in `meltdown-apk-cache` under the temp folder, one per checksum, so a second headset or
a rerun after a failed install does not download it again (#1437). They need only `adb` (and
`curl` for the bash script).

```sh
tools/update_quest.sh            # add --launch to start the game afterwards
```

```powershell
powershell -ExecutionPolicy Bypass -File tools\update_quest.ps1   # -Launch to start it without asking
```

The PowerShell script asks whether to start the game unless `-Launch` or
`-UninstallFirst` is given.

**Over Wi-Fi.** With the headset on the same network, connect it by USB once and run
`adb tcpip 5555`, unplug it, find its IP address in the headset's Wi-Fi settings and run
`adb connect <headset-ip>:5555`. `adb devices` should then list `<headset-ip>:5555 device`,
and the scripts update it like a cabled one. Every headset listed as `device` is updated;
ones listed as `offline` or `unauthorized` are skipped (put the headset on and allow USB
debugging).

**Different signature.** If a headset holds a copy signed with another key (an older
build), the update stops for that headset and says so. Run again with `--uninstall-first`
(`-UninstallFirst` in PowerShell) to remove that copy and install; its saved data is lost.

## Installing it

1. With the headset connected and developer mode on, either drag the APK onto the headset
   in Meta Quest Developer Hub, or run:

   ```sh
   adb install -r meltdown-quest-debug.apk
   ```

   With two headsets connected, add `-s <serial>` using a serial from `adb devices`.
2. In the headset open **Library**, choose **Unknown Sources**, and start
   **Descent: Meltdown**.

Builds from `main` are signed with a stable debug key, so `install -r` updates in place.
If an install fails because a copy with a different signature is already present (an
older build or a local build), remove the old one first; its saved data is lost:

```sh
adb uninstall io.github.nolesszz.meltdown
```

To build the same APK locally, see `tools/build.sh quest`.

## Logging the view (dark-view reports)

If the view goes dark in the headset (#651, #664), start the game with the `MELTDOWN_VIEW`
log on. With the headset connected over USB or Wi-Fi, clear the old log and start the game
with the log switched on (`-S` stops a copy that is already running):

```sh
adb logcat -c
adb shell am start -S -n io.github.nolesszz.meltdown/com.godot.game.GodotAppLauncher --es meltdown_view_log 1
```

Fly until it goes dark, wait a few seconds, then save the lines to a file and send it:

```sh
adb logcat -d -s godot | grep MELTDOWN_VIEW > meltdown_view.log
```

In PowerShell use `Select-String MELTDOWN_VIEW` in place of `grep MELTDOWN_VIEW`. There is
one line a second while flying, plus one for each preset change and each time the cockpit
frame is re-placed around the head. Starting the game from the Library leaves the log off.

## Pulling checklist results and spoken notes

After marking steps in the dev menu's Test checklist, bring the results and every spoken
note to the PC with the headset connected (#1563):

```powershell
powershell -ExecutionPolicy Bypass -File tools\pull_checklist.ps1 -Checklist g6
```

It makes a folder under `checklist-results\` holding the results file, the notes as
`<checklist>_<step>_<time>.wav`, and `g6.md`: each step with its mark, and under each step
the name and length of its note. A note that matches no step is listed at the end.

If [whisper.cpp](https://github.com/ggml-org/whisper.cpp)'s `whisper-cli` is on PATH and a
`ggml-*.bin` model is beside it, in its `models` folder or named in
`MELTDOWN_WHISPER_MODEL`, the text of each note is added under it. The script installs and
uploads nothing; paste the report into the gate issue yourself.

## Pulling remarks

A remark is made during a run by holding both stick clicks and speaking (`N` on a flat
build): the game keeps the clip, a picture of what you saw and where you were (#2548). Close
the game, connect the headset, and bring every new remark to the PC (#2549):

```powershell
powershell -ExecutionPolicy Bypass -File tools\pull_remarks.ps1
```

It makes a dated folder under `remarks\` holding each new remark's clip (`.wav`) and picture
(`.png`), a copy of the game's `remarks.json`, and `remarks.md`: each remark with its place,
level, position, run time, seed, build, clip length and picture. `remarks\pulled.txt`
remembers what was pulled, so the next pull takes only remarks made since. A clip or picture
that did not arrive whole (its size is checked against the headset's) is named in
`remarks.md` and tried again next time.

Add `-Clear` to remove the remarks from the headset once every file has copied; nothing is
removed after a pull that missed a file. The script installs and uploads nothing.
