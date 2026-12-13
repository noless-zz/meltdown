#!/usr/bin/env bash
# Checks the quest-pc runner scripts (#2279, DEV-6) as far as they run off Windows:
# tools/quest_pc_setup.ps1 registers a task that starts at log on, in the owner's
# interactive session, never a service, and writes no token; tools/quest_pc_runner_loop.ps1
# starts run.cmd again after it exits; tools/quest_pc_check.ps1 prints one OK or TODO
# line per need. Stand-ins for adb, git, Godot, powercfg and cmd.exe are in
# tools/fixtures/quest_pc/bin. Needs pwsh, which GitHub's Ubuntu runners have.
# Usage: tools/test_quest_pc_runner.sh
set -euo pipefail

tools="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fixtures="$tools/fixtures/quest_pc"
failures=0

work="$(mktemp -d)"
listener=""
cleanup() {
	if [ -n "$listener" ]; then kill "$listener" 2> /dev/null || true; fi
	rm -rf "$work"
}
trap cleanup EXIT

pass() {
	echo "ok   $1"
}

fail() {
	echo "FAIL $1" >&2
	echo "$output" >&2
	failures=$((failures + 1))
}

# A configured runner folder (run.cmd and the .runner file config.cmd writes), with a space.
runner="$work/actions runner"
mkdir -p "$runner"
echo '@echo off' > "$runner/run.cmd"
echo '{"agentName": "quest-pc"}' > "$runner/.runner"

setup() {
	status=0
	output="$(pwsh -NoProfile -NonInteractive -File "$tools/quest_pc_setup.ps1" "$@" 2>&1)" || status=$?
}

# --- setup ---
before="$(find "$runner" -type f | sort)"
setup -RunnerDir "$runner" -DryRun
if [ "$status" -eq 0 ] && grep -q '^Trigger: at log on of ' <<< "$output" \
	&& grep -q 'only while signed in, in that interactive session (not a service, not session 0)' <<< "$output" \
	&& grep -qF -- "-File \"$runner/meltdown_runner_loop.ps1\" -RunnerDir \"$runner\"" <<< "$output" \
	&& grep -qx 'Dry run: nothing registered.' <<< "$output" && [ "$(find "$runner" -type f | sort)" = "$before" ]; then
	pass "setup dry run: at log on, interactive, runs the loop on the runner folder, writes nothing"
else
	fail "setup dry run: at log on, interactive, runs the loop on the runner folder, writes nothing"
fi

setup -RunnerDir "$work/nowhere" -DryRun
if [ "$status" -eq 1 ] && [ "$(wc -l <<< "$output")" -eq 1 ] && grep -q 'No run.cmd in' <<< "$output"; then
	pass "setup: a folder without run.cmd stops with one line"
else
	fail "setup: a folder without run.cmd stops with one line"
fi

mkdir -p "$work/unconfigured"
cp "$runner/run.cmd" "$work/unconfigured/"
setup -RunnerDir "$work/unconfigured" -DryRun
if [ "$status" -eq 1 ] && grep -q 'run its config.cmd first' <<< "$output"; then
	pass "setup: a runner not configured yet is sent to config.cmd; the script configures nothing itself"
else
	fail "setup: a runner not configured yet is sent to config.cmd; the script configures nothing itself"
fi

setup -RunnerDir "$runner"
if [ "$status" -eq 1 ] && grep -q 'Run this on the Windows PC' <<< "$output" && [ "$(find "$runner" -type f | sort)" = "$before" ]; then
	pass "setup off Windows: registers nothing and says where to run it"
else
	fail "setup off Windows: registers nothing and says where to run it"
fi

setup -RunnerDir "$runner" -Remove -DryRun
if [ "$status" -eq 0 ] && grep -qx "Would unregister the scheduled task 'Meltdown quest-pc runner'." <<< "$output"; then
	pass "setup -Remove: names the task it unregisters"
else
	fail "setup -Remove: names the task it unregisters"
fi

# What the task is, read from the code outside the help blocks: at log on, interactive,
# limited rights; no service, no runner configuration, no token, no download.
code="$(sed '/^<#/,/^#>/d; /^[[:space:]]*#/d' "$tools/quest_pc_setup.ps1" "$tools/quest_pc_runner_loop.ps1")"
output="$(grep -nE -i 'New-Service|sc\.exe|svc\.cmd install|runasservice|config\.cmd --|token|password|Invoke-WebRequest|Install-' <<< "$code" || true)"
if [ -z "$output" ] && grep -qF -- "New-ScheduledTaskTrigger -AtLogOn -User \$user" <<< "$code" \
	&& grep -qF -- '-LogonType Interactive -RunLevel Limited' <<< "$code"; then
	pass "setup: the task is at log on and interactive; no service install, no configuration, no token"
else
	output="$output"$'\n'"(the task lines were not found as expected)"
	fail "setup: the task is at log on and interactive; no service install, no configuration, no token"
fi

# --- the loop: run.cmd exits at once, and is started again ---
runs="$work/runs.log"
: > "$runs"
status=0
output="$(ComSpec="$fixtures/bin/cmd" STUB_RUN_LOG="$runs" timeout 8 \
	pwsh -NoProfile -NonInteractive -File "$tools/quest_pc_runner_loop.ps1" -RunnerDir "$runner" -WaitSeconds 1 2>&1)" || status=$?
if [ "$status" -eq 124 ] && [ "$(grep -cx 'run /c run.cmd' "$runs")" -ge 2 ] \
	&& grep -q 'run.cmd exited with code 1; starting it again in 1 s.' "$runner/meltdown_runner_loop.log"; then
	pass "loop: run.cmd is started again each time it exits, and each exit is logged"
else
	output="$output"$'\n'"$(cat "$runs" "$runner/meltdown_runner_loop.log" 2> /dev/null || true)"
	fail "loop: run.cmd is started again each time it exits, and each exit is logged"
fi

# --- the check ---
# A stand-in for the runner's process. Not Runner.Listener itself: a GitHub-hosted CI
# machine runs one of its own. A script's process takes the script's file name.
fake_runner="MeltdownFakeRun"
check() {
	status=0
	output="$(PATH="$fixtures/bin:$PATH" pwsh -NoProfile -NonInteractive -File "$tools/quest_pc_check.ps1" \
		-RunnerProcess "$fake_runner" 2>&1)" || status=$?
}

printf '#!/bin/sh\nsleep 60\n' > "$work/$fake_runner"
chmod +x "$work/$fake_runner"
"$work/$fake_runner" &
listener=$!
sleep 1
export XR_RUNTIME_JSON='C:\Program Files\Meta XR Simulator\meta_openxr_simulator.json'
export STUB_ADB_DEVICES='2G0YC1ZF8B0B5T\tdevice'
check
if grep -q '^OK    runner: running in session' <<< "$output" && grep -q '^OK    OpenXR runtime: Meta XR Simulator' <<< "$output" \
	&& grep -q '^OK    Godot: godot reports 4.7.2' <<< "$output" && grep -qx 'OK    adb: a headset answers' <<< "$output" \
	&& grep -q '^OK    git lfs: git-lfs/' <<< "$output" && grep -qx 'OK    sleep: never sleeps while plugged in' <<< "$output" \
	&& grep -q '^TODO  start at log on: cannot check off Windows' <<< "$output" && [ "$status" -eq 1 ]; then
	pass "check: one OK line per need that is met (the task itself is only seen on Windows)"
else
	fail "check: one OK line per need that is met (the task itself is only seen on Windows)"
fi

kill "$listener" 2> /dev/null || true
wait "$listener" 2> /dev/null || true
listener=""
export XR_RUNTIME_JSON='C:\ProgramData\Oculus\oculus_openxr_64.json'
export STUB_ADB_DEVICES='2G0YC1ZF8B0B5T\tunauthorized'
STUB_GODOT_VERSION='4.6.1.stable' STUB_NO_LFS=1 STUB_SLEEP_AC=0x00000384 check
todo="$(grep -c '^TODO' <<< "$output" || true)"
if [ "$status" -eq 1 ] && [ "$todo" -eq 7 ] && grep -q '^TODO  runner: not running' <<< "$output" \
	&& grep -q "make Meta XR Simulator the active OpenXR runtime" <<< "$output" \
	&& grep -q "reports '4.6.1.stable', not 4.7.2" <<< "$output" && grep -q '^TODO  adb: no headset answers' <<< "$output" \
	&& grep -q '^TODO  git lfs: not installed' <<< "$output" && grep -q 'sleeps after 15 min plugged in' <<< "$output" \
	&& grep -qx '7 thing(s) to do before device runs can start unattended (docs\\quest-pc-runner.md).' <<< "$output"; then
	pass "check: each unmet need is a TODO line saying what to do, and the run ends with a count"
else
	fail "check: each unmet need is a TODO line saying what to do, and the run ends with a count"
fi

# The version the check wants is the one the simulator job wants.
output="$(grep -E "^\\\$godotVersion = '" "$tools/simulator_acceptance.ps1")"
if grep -qF "'$(sed -nE "s/^[[:space:]]*\[string\]\\\$GodotVersion = '([^']+)'.*/\1/p" "$tools/quest_pc_check.ps1")'" <<< "$output"; then
	pass "check: wants the same Godot version as tools/simulator_acceptance.ps1"
else
	fail "check: wants the same Godot version as tools/simulator_acceptance.ps1"
fi

if [ "$failures" -gt 0 ]; then
	echo "$failures check(s) failed" >&2
	exit 1
fi
echo "All quest-pc runner checks passed"
