# Measuring a frame step's parts without a headset

A step with the `frame_budget` check reports where its CPU time goes: the simulation tick, the
robots, the view update, and each view system in it. Those are taken when a frame is drawn, and a
headless Godot draws none. `--acceptance-headless-parts` makes such a step sample them anyway
(#2720), so a change can be measured before and after without editing code:

```sh
godot --headless --path game --import
godot --headless --path game -- --acceptance=m6 --acceptance-steps=stress_scene_frames --acceptance-headless-parts
```

The numbers are in the step's message, and as `cpu_*_mean_ms` and `cpu_*_p95_ms` in the report file
the log names. Both say that the run was headless.

- The switch is read only in an acceptance run, and only on a headless display.
- It judges nothing: `frame_budget` stays skipped, and no limit is applied.
- It turns off the sleep a headless Godot adds to every frame (6.9 ms), while the step runs.
- A frame counts as 1/60 s of the step's settle and measure seconds, whatever it took, so every run
  samples the same ticks. A replay is flown once, so a long step ends with its replay.

## A before and after

1. Use one machine with nothing else running, and an imported clone for each side.
2. Run each side at least five times, alternating: before, after, before, after.
3. Compare the median over the runs of the changed part's own mean, not the whole view update. The
   whole moves by 10 to 20% between runs of the same code, all parts together.
4. Give both medians and the range of each side. If the ranges overlap, the change is not shown.

## What it cannot say

Nothing is drawn, so draw submission, GPU time and draw calls are missing, and calls into the
render server cost less than on the headset. The last transform updates of a frame are not timed.
The numbers compare two versions of a script on one machine. Only the Quest says what a frame costs
there (PRF-1, PRF-2, decision record 0005).
