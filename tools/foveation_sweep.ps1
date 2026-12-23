<#
.SYNOPSIS
Runs the foveation suite on the Quest 3 once for each foveation setting and puts
the answers in one table (#1524, part 3 of #734).

.DESCRIPTION
The owner's one sitting for the foveation question (#734): each setting is one
device_acceptance.ps1 run of the `foveation` suite (m1's test-tunnel steps
view_not_flat and frame_budget, same checks and limits), started with that
setting's intent extras. In order: off; levels 1, 2 and 3 with dynamic off;
level 1 with dynamic on. Once a fixed level fails view_not_flat the higher
fixed levels are not tried, and the sweep goes on to the dynamic row.

At the end it prints one table and saves it as summary.md in -OutDir: the
setting, the level the game's MELTDOWN_FOVEATION lines read back, view_not_flat
pass or fail, frame p95 and dropped frames. A run that could not start (no
headset, the headset locked) says so in its row. Each setting's reports,
screenshots and device log are in its own folder under -OutDir.

The table is for the owner to choose a default from (#734, in a decision
record); the sweep itself does not judge, so it exits 0 once the table is
written.

Runs in Windows PowerShell 5.1 with nothing beyond adb. By hand:
  powershell -ExecutionPolicy Bypass -File tools\foveation_sweep.ps1

.PARAMETER Serial
The headset to use when more than one is listed; ANDROID_SERIAL when not given.

.PARAMETER Force
Install the newest build on the first run even when the headset already holds it.

.PARAMETER UnlockWaitSeconds
Handed to every setting's run (#2858): how long each waits for you to unlock the
headset, which can lock again between settings. 0 (the default) does not wait, a
negative value waits with no limit.

.PARAMETER DeviceParameters
More parameters for every device_acceptance.ps1 run, as given. The tests
(tools/test_foveation_sweep.sh) use it to shorten the waits.
#>
[CmdletBinding()]
param(
	[string]$OutDir = 'build/device-acceptance/foveation',
	[string]$Serial = '',
	[switch]$Force,
	[int]$UnlockWaitSeconds = 0,
	[hashtable]$DeviceParameters = @{}
)

$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'acceptance_common.ps1')
. (Join-Path $PSScriptRoot 'acceptance_foveation.ps1')

$deviceScript = Join-Path $PSScriptRoot 'device_acceptance.ps1'
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$OutDir = (Resolve-Path -LiteralPath $OutDir).Path

$table = @()
$failedFixed = $null
$first = $true
foreach ($row in (Get-FoveationSweepRows)) {
	if ($row.Fixed -and $failedFixed) {
		$table += New-FoveationSkippedRow $row "not tried: $failedFixed failed view_not_flat"
		continue
	}
	$dir = Join-Path $OutDir $row.Slug
	$params = @{ Suite = 'foveation'; OutDir = $dir; Foveation = $row.Level; FoveationDynamic = $row.Dynamic; UnlockWaitSeconds = $UnlockWaitSeconds }
	if ($Serial) {
		$params.Serial = $Serial
	}
	if ($Force -and $first) {
		$params.Force = $true
	}
	foreach ($key in $DeviceParameters.Keys) {
		$params[$key] = $DeviceParameters[$key]
	}
	$first = $false
	Write-Host ''
	Write-Host "=== Foveation sweep: $($row.Label) ==="
	# In this process, so -DeviceParameters can be passed on as given; the
	# run's `exit` ends only that script. Its verdict is read from result.json.
	try {
		& $deviceScript @params | Out-Host
	} catch {
		Write-Host "The run for $($row.Label) stopped: $($_.Exception.Message)"
		if (-not (Test-Path -LiteralPath (Join-Path $dir 'result.json'))) {
			Write-RunResult -OutDir $dir -Target 'headset' -Status 'failed' -Reason $_.Exception.Message -Reports @()
		}
	}
	$read = Read-FoveationRow $row $dir
	$table += $read
	if ($row.Fixed -and $read.ViewFailed) {
		$failedFixed = $row.Label
	}
}

$summary = Format-FoveationSummary $table $OutDir
Write-Utf8File -Path (Join-Path $OutDir 'summary.md') -Text (($summary -join "`n") + "`n")
Write-Host ''
# Prints the table, and adds it to the job summary when there is one.
Write-JobSummary $summary
exit 0
