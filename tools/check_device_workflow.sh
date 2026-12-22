#!/usr/bin/env bash
# Checks the device acceptance workflow without the owner's runner (#154):
# the YAML parses, it has only the manual and scheduled triggers (never pull
# requests or pushes: it runs on the owner's PC), the schedule runs once a week
# in the night before Saturday, not every night (#2754, decision record 0018),
# every job on the PC is limited to main, and every PowerShell script in
# tools/ parses. Also #1517:
# the workflow sets no wait in seconds, since the scripts work theirs out from
# the suites asked for (acceptance_wait.ps1), and both jobs on the PC share
# one time limit, 300 minutes for the nightly run. And no step waits for somebody to
# unlock the headset, since the weekly run has nobody there (#2858).
# Usage: tools/check_device_workflow.sh [workflow file]
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
workflow="${1:-$root/.github/workflows/device-acceptance.yml}"

python3 - "$workflow" <<'PY'
import re
import sys

import yaml

path = sys.argv[1]
with open(path, encoding="utf-8") as handle:
    workflow = yaml.safe_load(handle)

problems = []
# PyYAML reads the bare key `on` as the boolean True.
triggers = workflow.get("on", workflow.get(True))
if not isinstance(triggers, dict):
    problems.append("the triggers are not a mapping")
    triggers = {}
if set(triggers) != {"workflow_dispatch", "schedule"}:
    problems.append("triggers must be exactly workflow_dispatch and schedule, found %s" % sorted(triggers))
# The full run is long: once a week and before a gate, not every night (#2754,
# decision record 0018). 01:23 UTC on Saturday is 03:23 in Israel in winter.
crons = [str((entry or {}).get("cron", "")) for entry in (triggers.get("schedule") or [])]
if crons != ["23 1 * * 6"]:
    problems.append("the schedule must run once a week, '23 1 * * 6' (the night before Saturday), found %s" % crons)
suite = triggers.get("workflow_dispatch", {}) or {}
if (suite.get("inputs", {}).get("suite", {}) or {}).get("default") != "all":
    problems.append("the manual dispatch needs a suite input that defaults to all")
for name, job in workflow.get("jobs", {}).items():
    runs_on = job.get("runs-on")
    labels = runs_on if isinstance(runs_on, list) else [runs_on]
    if "self-hosted" in labels:
        if labels != ["self-hosted", "quest-pc"]:
            problems.append("job %s must run on [self-hosted, quest-pc]" % name)
        if "refs/heads/main" not in str(job.get("if", "")):
            problems.append("job %s runs on the owner's PC but is not limited to main" % name)
        if "permissions" in job:
            problems.append("job %s on the owner's PC must not widen the token's permissions" % name)

# A fixed wait handed to a script overrides the one it works out; 900 s cut the
# 27 Nov nightly run off in m3 (#1504, #1517).
if any("TIMEOUT_SECONDS" in str(key).upper() for key in (workflow.get("env") or {})):
    problems.append("the workflow sets a wait in seconds in env; the scripts work their own out")
pc_limits = {}
for name, job in workflow.get("jobs", {}).items():
    for key in job.get("env") or {}:
        if "TIMEOUT_SECONDS" in str(key).upper():
            problems.append("job %s sets a wait in seconds in env; the scripts work their own out" % name)
    for step in job.get("steps") or []:
        if "-timeoutseconds" in str(step.get("run", "")).lower():
            problems.append(
                "job %s passes -TimeoutSeconds in step '%s'; the script works its wait out from the suites"
                % (name, step.get("name", "?"))
            )
        # Anything but a plain 0, a variable included, could make the run wait.
        for value in re.findall(r"-unlockwaitseconds[\s:=]*(\S*)", str(step.get("run", "")).lower()):
            if value != "0":
                problems.append(
                    "job %s passes -UnlockWaitSeconds %s in step '%s'; nobody is there to unlock the headset"
                    % (name, value, step.get("name", "?"))
                )
    runs_on = job.get("runs-on")
    if "self-hosted" in (runs_on if isinstance(runs_on, list) else [runs_on]):
        pc_limits[name] = str(job.get("timeout-minutes", ""))
for name, limit in pc_limits.items():
    # The scheduled run has no inputs, so the rule must name the schedule itself.
    for needed in ("github.event_name == 'schedule'", "inputs.suite == 'nightly'", "inputs.suite == 'all'", "&& 300"):
        if needed not in limit:
            problems.append("job %s: timeout-minutes must give the nightly run and `all` 300 minutes (no \"%s\" in it)" % (name, needed))
if len(set(pc_limits.values())) > 1:
    problems.append("the jobs on the owner's PC must share one timeout-minutes rule")

if workflow.get("permissions") != {"contents": "read"}:
    problems.append("the workflow's default permissions must be contents: read")

for problem in problems:
    print("FAIL %s" % problem, file=sys.stderr)
if problems:
    sys.exit(1)
print("ok   %s: triggers, weekly schedule, runners, permissions and waits" % path)
PY

# Windows PowerShell 5.1 runs these on the PC; PowerShell 7 parses the same
# grammar, so a syntax error shows up here first.
# The single-quoted text is PowerShell, not bash.
# shellcheck disable=SC2016
TOOLS_DIR="$root/tools" pwsh -NoProfile -NonInteractive -Command '
	$failed = 0
	foreach ($file in Get-ChildItem -Path $env:TOOLS_DIR -Filter *.ps1) {
		$tokens = $null
		$errors = $null
		[System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$errors) | Out-Null
		if ($errors.Count -gt 0) {
			$failed += 1
			foreach ($e in $errors) { Write-Host "FAIL $($file.Name):$($e.Extent.StartLineNumber): $($e.Message)" }
		} else {
			Write-Host "ok   $($file.Name) parses"
		}
	}
	exit $failed
'
