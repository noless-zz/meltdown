# The quest-pc runner

The `Device acceptance` workflow runs its headset job and its simulator job on the owner's
Windows PC, the self-hosted runner labelled `quest-pc` (DEV-6, decision record 0005,
`docs/device-acceptance.md`). When that runner is offline, a scheduled run waits in
`pending` until someone starts it. This page keeps it running by itself (#2279).

The runner must run inside the owner's signed-in desktop session, not as a Windows
service: a service runs in session 0, which has no desktop, so the simulator job skips
("running as a Windows service", `tools/simulator_acceptance.ps1`).

## One-time setup

All in the owner's own session, in a normal PowerShell window (not as administrator):

1. Register the runner with GitHub if it is not registered yet: in the repository's
   Settings, Actions, Runners, New self-hosted runner, follow GitHub's steps, give it the
   label `quest-pc`, and answer **no** when `config.cmd` asks to run it as a service. The
   registration token stays in that step; nothing in this repository asks for it or keeps it.
2. Register the task that starts the runner at log on:

   ```powershell
   powershell -ExecutionPolicy Bypass -File tools\quest_pc_setup.ps1 -RunnerDir C:\actions-runner
   ```

   with the runner's own folder (the one holding `run.cmd`). Add `-DryRun` first to see what
   it would register. The script copies `quest_pc_runner_loop.ps1` into that folder and
   registers the task **Meltdown quest-pc runner**: at log on of this user, in this
   interactive session, limited rights. The task runs the loop, which starts `run.cmd` and
   starts it again 30 s after it exits; each start and exit goes to
   `meltdown_runner_loop.log` in the runner's folder. The task starts it at once too.
3. Close any other window that runs `run.cmd`, so only the task's copy runs.
4. Run the check (below) and fix each TODO line.

To undo it: `tools\quest_pc_setup.ps1 -RunnerDir C:\actions-runner -Remove`.

## After a restart

Sign in. The task starts the runner, and it shows as online under the repository's
runners within a minute. Nothing else is needed, unless the check says otherwise.

## The check

```powershell
powershell -ExecutionPolicy Bypass -File tools\quest_pc_check.ps1
```

It only reads, and prints one line per thing an unattended run needs, `OK` or `TODO` with
what to do: the runner is running in a signed-in session; the task above is registered;
Meta XR Simulator is the active OpenXR runtime; Godot is found (`-Godot`, else `GODOT_PATH`,
else `godot` on the PATH) and is 4.7.2; `adb` finds a headset; `git lfs` is installed; the
PC does not sleep while plugged in. It exits 1 when any line is TODO.

## The owner's own Windows choices

These change how the PC behaves for everything, so the scripts leave them alone:

- **Automatic sign-in after a restart.** The task starts at log on, so after a restart
  (for example a Windows update at night) the runner only comes back once someone signs in.
  Turning on automatic sign-in for this account closes that gap; it also means anyone at
  the PC is signed in as the owner.
- **No sleep while plugged in.** In Settings, System, Power, set "When plugged in, put my
  device to sleep after" to Never. A sleeping PC drops the runner and misses the 03:23 run.
  The check reads this setting.

The headset's own needs for an unattended run are in `docs/device-acceptance.md`.
