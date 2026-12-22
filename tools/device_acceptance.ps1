<#
.SYNOPSIS
Runs an acceptance suite on the connected Quest 3 and collects its report (#154).

.DESCRIPTION
The headset half of the device acceptance workflow
(.github/workflows/device-acceptance.yml, DEV-6, decision record 0005). Installs
the newest `main` build from the main-latest release after checking its
checksum, keeps the headset awake, starts the game with the acceptance intent
extra, waits for the runner's exit line in the log, and writes the reports,
screenshots, the steps' own pictures (pictures/, #2533) and device log to
-OutDir with a result.json (see acceptance_common.ps1).

After an adb drop (the headset resets its USB, #1436) it waits for the
headset to come back on cable or Wi-Fi before deciding anything, and at the
end reads the reports the game left in its own storage, so a lost log stream
does not lose results.

Exit codes: 0 when the suite passed, or nothing could run (no headset
connected, or the headset locked or asleep: a clean skip, said in the output),
1 when anything failed or the report is missing. What an unattended nightly
run needs from the headset is in docs/device-acceptance.md.

Runs in Windows PowerShell 5.1 with nothing beyond adb. By hand:
  powershell -ExecutionPolicy Bypass -File tools\device_acceptance.ps1 -Suite m1

.PARAMETER Serial
The headset to use when more than one is listed; ANDROID_SERIAL when not given.

.PARAMETER Unattended
Nobody wears the headset: m0's controllers_bound step skips, not fails, when the
controllers are asleep. Also on for scheduled workflow runs and `-Suite nightly`.

.PARAMETER Force
Install even when the headset already holds the release's build. Without it,
the download and install are skipped when the checksum of the APK on the
headset equals the release's (#1437). Also MELTDOWN_FORCE_INSTALL=1.

.PARAMETER Suite
The suite name the game's --acceptance switch takes; `all` runs every suite but
the by-name-only ones (foveation, #1524), `nightly` also leaves out the
manual-only soak (#812). Each runs to its end in
one command: the wait for the exit line comes from the suites asked for.

.PARAMETER Steps
Only these steps, by id, in suite order (#1937): `-Steps steep_view_frames` or
`-Steps base_layout_frames,tavern_crowd_frames`. They are looked up in -Suite
(`all` when not given) and passed as the intent extra meltdown_acceptance_steps.
A name in none of those suites fails the run before anything is installed or
started. The wait and the summary table cover only the named steps.

.PARAMETER Foveation
A foveation level, 0 to 3, for this launch (#1524): passed as the intent extra
meltdown_foveation, which the game reads at start (FoveationSwitch, #738). Not
given: the game keeps its own setting.

.PARAMETER FoveationDynamic
`on` or `off`, passed as the intent extra meltdown_foveation_dynamic. Not given:
the game keeps its own setting. tools\foveation_sweep.ps1 runs every setting.

.PARAMETER Record
Records the headset with scrcpy while the suite runs, at the bitrate and size in
tools\acceptance_record.json, and cuts one clip per failed, timed-out or
still-running step into `clips` beside the report with ffmpeg (#1848,
acceptance_record.ps1). The summary names each failed step's clip and says the
run was recorded. Needs scrcpy (and ffmpeg for the clips); installs nothing.

.PARAMETER KeepPassing
With -Record: a clip for every step, passing and skipped ones too.

.PARAMETER KeepFull
With -Record: keep the whole-run video (recording.mkv) after cutting.

.PARAMETER UnlockWaitSeconds
For a run with the owner at hand (#2858): when the headset is locked or asleep at the
lock check, ask him to unlock it and wait this many seconds before skipping. 0 (the
default) skips at once, so unattended runs never hang; a negative value waits with no
limit (acceptance_unlock.ps1).

.PARAMETER TimeoutSeconds
How long to wait for the game's exit line. 0 (the default) works it out from the
suites asked for: the sum of their steps' time limits plus a margin
(acceptance_wait.ps1, #1504). Any other value is used as given.
#>
[CmdletBinding()]
param(
	[string]$Suite = 'all',
	# Only these step ids, in suite order (#1937); none: every step of the suites.
	# PowerShell names are case-blind: no other variable here may be called $steps.
	[string[]]$Steps = @(),
	[string]$OutDir = 'build/device-acceptance/headset',
	# 0: the sum of the suites' step time limits plus a margin (#1504).
	[int]$TimeoutSeconds = 0,
	[int]$PollSeconds = 5,
	# One more on each step line; none before the first step or after the exit line.
	[int]$ScreenshotEverySeconds = 5,
	[int]$MaxScreenshots = 60,
	# A process that is gone this long after the start, with no exit line, crashed.
	[int]$StartGraceSeconds = 30,
	# A game never in the foreground this long after the start, with no step
	# line, is behind a lock screen or a system dialog: the run skips.
	[int]$ForegroundGraceSeconds = 60,
	# How long to wait for the headset to reappear on adb around an install (#589).
	[int]$DeviceWaitSeconds = 20,
	# Time for the display to come on after the wake-up key, before the lock check.
	[int]$WakeSeconds = 3,
	# How long to wait for the owner to unlock the headset: 0 not at all, negative no limit (#2858).
	[int]$UnlockWaitSeconds = 0,
	# Between activity lookups; one can come back empty right after an install (#1392).
	[int]$ResolveRetrySeconds = 1,
	# The headset's log buffer, raised so start-up lines survive a busy log (#599).
	[string]$LogBufferSize = '16M',
	[string]$Serial = '',
	[switch]$Unattended,
	# How long to wait for the headset after an adb drop before giving up (#1436).
	[int]$ReconnectSeconds = 300,
	[int]$ReconnectPollSeconds = 2,
	# Install even when the headset already has this build (#1437); also MELTDOWN_FORCE_INSTALL=1.
	[switch]$Force,
	# -1: not given. Passed to the game as intent extras (#1524, acceptance_foveation.ps1).
	[ValidateRange(-1, 3)][int]$Foveation = -1,
	[ValidateSet('', 'on', 'off')][string]$FoveationDynamic = '',
	# Record the headset and cut a clip per failed step (#1848, acceptance_record.ps1).
	[switch]$Record,
	[switch]$KeepPassing,
	[switch]$KeepFull
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

. (Join-Path $PSScriptRoot 'acceptance_common.ps1')
. (Join-Path $PSScriptRoot 'acceptance_headset.ps1')
. (Join-Path $PSScriptRoot 'acceptance_unlock.ps1')
. (Join-Path $PSScriptRoot 'acceptance_recover.ps1')
. (Join-Path $PSScriptRoot 'apk_cache.ps1')
. (Join-Path $PSScriptRoot 'acceptance_progress.ps1')
. (Join-Path $PSScriptRoot 'acceptance_wait.ps1')
. (Join-Path $PSScriptRoot 'acceptance_foveation.ps1')
. (Join-Path $PSScriptRoot 'acceptance_record.ps1')
. (Join-Path $PSScriptRoot 'acceptance_stop.ps1')
. (Join-Path $PSScriptRoot 'acceptance_suite_run.ps1')
$script:deviceWaitSeconds = $DeviceWaitSeconds
$script:warnings = New-Object System.Collections.Generic.List[string]

# Overridable for testing without the network or a headset (test_device_acceptance.sh).
$releaseUrl = if ($env:MELTDOWN_RELEASE_URL) { $env:MELTDOWN_RELEASE_URL } else { 'https://github.com/noless-zz/meltdown/releases/download/main-latest' }
$apkName = 'meltdown-quest-debug.apk'
$package = 'io.github.nolesszz.meltdown'
# Godot's Android activity; asked from the package manager first. Only the
# launcher activity is exported, so only it can be started from adb (#1392).
$fallbackActivity = "$package/com.godot.game.GodotAppLauncher"
$intentExtra = 'meltdown_acceptance'

# A fixed 900 s cut the nightly suite off in m3 (#1504): the wait follows the suites asked for,
# and with -Steps the steps named (#1937), which are checked here even when -TimeoutSeconds is given.
$stepNames = ConvertTo-StepNames $Steps
if ($TimeoutSeconds -le 0 -or $stepNames.Count -gt 0) {
	$wait = Get-AcceptanceWait -Suite $Suite -GameDir (Join-Path (Split-Path -Parent $PSScriptRoot) 'game') -Steps $stepNames
	if ($TimeoutSeconds -le 0) {
		$TimeoutSeconds = $wait.Seconds
		Write-Host (Format-AcceptanceWaitLine $wait)
	}
}
$asked = if ($stepNames.Count -gt 0) { "Suite ``$Suite``, steps ``$($stepNames -join ',')``" } else { "Suite ``$Suite``" }

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path
$shotDir = Join-Path $OutDir 'screenshots'
# What -Record left for the summary and result.json, once the run is over (#1848).
$script:recordDone = @{ Clips = @(); Lines = @(); Warnings = @() }

$unknownSteps = if ($stepNames.Count -gt 0) { Get-UnknownStepsProblem $wait } else { $null }
if ($unknownSteps) {
	Stop-Run 'failed' "Nothing ran: $unknownSteps. The step ids are the ``id`` fields in game/acceptance/suites."
}
if (-not (Get-Command adb -ErrorAction SilentlyContinue)) {
	Stop-Run 'failed' 'adb is not on the runner''s PATH (install Android platform-tools)'
}
$recording = $null
if ($Record) {
	# Said before anything is installed or started, so a missing scrcpy costs nothing.
	$recordTools = Get-RecordTools
	if ($recordTools.Problem) {
		Stop-Run 'failed' $recordTools.Problem
	}
	if ($recordTools.Warning) {
		Write-Host $recordTools.Warning
	}
}

# 1. A headset, or a clean skip.
$serials = Get-AdbSerials
if ($serials.Count -eq 0) {
	Stop-Run 'skipped' 'No headset is connected (adb devices lists none in the device state), so nothing ran. Connect the Quest by USB or ADB over Wi-Fi and dispatch the workflow again.'
}
$namedBy = if ($Serial) { '-Serial' } else { 'ANDROID_SERIAL' }
$choice = Select-Headset -Serials $serials -Named $(if ($Serial) { $Serial } else { $env:ANDROID_SERIAL }) -NamedBy $namedBy
if (-not $choice.Serial) {
	Stop-Run 'skipped' "Nothing ran: $($choice.Note)"
}
$script:serial = $choice.Serial
Write-Host "Headset: $script:serial"
if ($choice.Note) {
	Write-Host $choice.Note
}
# Said in the PR for #1436: a scheduled workflow run or the nightly suite has nobody wearing the headset.
$unattendedRun = $Unattended -or $env:GITHUB_EVENT_NAME -eq 'schedule' -or $Suite -eq 'nightly'
$startExtras = @('--es', $intentExtra, $Suite)
if ($stepNames.Count -gt 0) {
	$startExtras += @('--es', 'meltdown_acceptance_steps', ($stepNames -join ','))
	Write-Host "Only steps $($stepNames -join ', ') of $Suite, in suite order."
}
if ($unattendedRun) {
	$startExtras += @('--es', 'meltdown_unattended', '1')
	Write-Host 'Unattended run: controllers asleep in m0/controllers_bound are reported skipped.'
}
$foveationExtras = Get-FoveationExtras -Level $Foveation -Dynamic $FoveationDynamic
if ($foveationExtras.Count -gt 0) {
	$startExtras += $foveationExtras
	Write-Host "Foveation for this launch: $($foveationExtras -join ' ')"
}

Install-ReleaseBuild

# Said whenever the headset cannot show the game, with what an unattended run needs.
$lockAdvice = 'Put the headset on and unlock it, then run again. An unattended nightly run needs the headset left unlocked on its charger; with a lock pattern set it skips (docs/device-acceptance.md).'

# 4. to 7. in acceptance_suite_run.ps1: they fill these in script scope.
$godotLines = @()
$exitCode = $null
$shots = 0
$foregroundShots = 0
$blocked = $null
$dropped = $null
$crashed = $false
$progress = $null
Invoke-HeadsetSuite

if ($blocked) {
	Stop-Run 'skipped' "Nothing ran: $blocked. $lockAdvice"
}

# 8. The verdict.
Write-Host "Screenshots: $shots, $foregroundShots with the game in the foreground"
if ($foregroundShots -eq 0) {
	$script:warnings.Add("no screenshot was taken while the game was in the foreground ($shots taken); the suite may have ended before the first one, or the headset showed something else.")
}
$outcome = Get-HeadsetOutcome -Lines $godotLines -ExitCode $exitCode -Dropped $dropped -Crashed $crashed `
	-Package $package -OutDir $OutDir -Suite $Suite -TimeoutSeconds $TimeoutSeconds -ReconnectSeconds $ReconnectSeconds
# Before the next run clears them (#2533); a dropped headset is not there to ask.
$pictures = [pscustomobject]@{ Copied = @(); Loose = @(); Problems = @() }
if (-not $dropped) {
	$pictures = Copy-HeadsetPictures -Package $package -OutDir $OutDir -Reports $outcome.Reports
}
foreach ($problem in $pictures.Problems) {
	$script:warnings.Add($problem)
}
if ($recording) {
	$stepRows = @()
	if ($progress) {
		$stepRows = $progress.Steps
	}
	$script:recordDone = Complete-Recording -Recording $recording -Steps $stepRows -OutDir $OutDir -KeepPassing:$KeepPassing -KeepFull:$KeepFull
	Set-RecordedReports -Reports $outcome.Reports -Clips $script:recordDone.Clips
}
$table = $null
if ($outcome.Reports.Count -gt 0) {
	$table = Format-ResultTable @([pscustomobject]@{ target = 'headset'; status = $outcome.Status; reason = $outcome.Reason; suites = $outcome.Reports })
}
$pictureLines = Format-PictureLines -Done $pictures -OutDir $OutDir
if ($pictureLines.Count -gt 0) {
	$table = @($table | Where-Object { $null -ne $_ }) + @('') + $pictureLines
}
Stop-Run $outcome.Status $outcome.Reason $outcome.Reports $table
