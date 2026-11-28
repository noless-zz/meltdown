<#
Foveation for device acceptance runs (#1524, part 3 of #734; PRF-1, PRF-2,
GFX-1, DEV-6). device_acceptance.ps1 passes -Foveation and -FoveationDynamic to
the game as the intent extras FoveationSwitch reads (game/xr/foveation_switch.gd);
foveation_sweep.ps1 runs the `foveation` suite once per setting and reads each
run's answers back into one table.

Dot-sourced by both. Runs in Windows PowerShell 5.1 and PowerShell 7, so
nothing here uses 7-only syntax.
#>

# The intent extras FoveationSwitch reads; game/xr/foveation_switch.gd is the source.
$script:FoveationLevelExtra = 'meltdown_foveation'
$script:FoveationDynamicExtra = 'meltdown_foveation_dynamic'
$script:FoveationLogPrefix = 'MELTDOWN_FOVEATION '

# The `am start` extras for a level (-1: not given) and dynamic ('', 'on' or
# 'off'). Nothing given, nothing added: the game keeps its project settings.
function Get-FoveationExtras {
	param([int]$Level = -1, [string]$Dynamic = '')
	$extras = @()
	if ($Level -ge 0) {
		$extras += @('--es', $script:FoveationLevelExtra, [string]$Level)
	}
	if ($Dynamic) {
		$extras += @('--es', $script:FoveationDynamicExtra, $Dynamic)
	}
	return , $extras
}

# The sweep's settings, in the order they run: off, then levels 1, 2 and 3
# fixed, then level 1 dynamic. `Fixed` rows stop at the first one that fails
# view_not_flat; the rows after it are not tried.
function Get-FoveationSweepRows {
	$rows = @([pscustomobject]@{ Label = 'off (level 0)'; Slug = 'off'; Level = 0; Dynamic = 'off'; Fixed = $false })
	foreach ($level in 1, 2, 3) {
		$rows += [pscustomobject]@{ Label = "level $level, dynamic off"; Slug = "level-$level"; Level = $level; Dynamic = 'off'; Fixed = $true }
	}
	$rows += [pscustomobject]@{ Label = 'level 1, dynamic on'; Slug = 'level-1-dynamic'; Level = 1; Dynamic = 'on'; Fixed = $false }
	return , $rows
}

# The levels the game's MELTDOWN_FOVEATION lines report in a device log, in
# order, a repeat left out: "2", or "2, then 0" when the level in use changed.
function Get-FoveationReadBack {
	param([string]$Path)
	if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
		return 'no device log'
	}
	$levels = New-Object System.Collections.Generic.List[string]
	foreach ($line in @(Get-Content -LiteralPath $Path -Encoding UTF8)) {
		$at = $line.IndexOf($script:FoveationLogPrefix)
		if ($at -lt 0) {
			continue
		}
		try {
			$level = [string](($line.Substring($at + $script:FoveationLogPrefix.Length) | ConvertFrom-Json).level)
		} catch {
			continue
		}
		if ($level -ne '' -and ($levels.Count -eq 0 -or $levels[$levels.Count - 1] -ne $level)) {
			$levels.Add($level)
		}
	}
	if ($levels.Count -eq 0) {
		return 'none logged'
	}
	return ($levels.ToArray() -join ', then ')
}

# A number from a step's measurements, two decimals for a time, or '-'.
function Format-FoveationNumber {
	param($Step, [string]$Field, [string]$Format)
	if ($null -eq $Step -or $null -eq $Step.measurements -or @($Step.measurements.PSObject.Properties.Name) -notcontains $Field) {
		return '-'
	}
	return [string]::Format([Globalization.CultureInfo]::InvariantCulture, $Format, $Step.measurements.$Field)
}

# One table row from a setting's run folder (result.json and device.log, as
# device_acceptance.ps1 leaves them). ViewFailed says whether view_not_flat failed.
function Read-FoveationRow {
	param($Row, [string]$Dir)
	$result = Read-RunResult -Path (Join-Path $Dir 'result.json') -Target 'headset'
	$steps = @()
	foreach ($report in @($result.suites)) {
		$steps += @($report.steps)
	}
	$view = @($steps | Where-Object { $_.id -eq 'view_not_flat' }) | Select-Object -First 1
	$frame = @($steps | Where-Object { $_.id -eq 'frame_budget' }) | Select-Object -First 1
	$note = ''
	if ($steps.Count -eq 0) {
		$note = "could not start ($($result.status)): $($result.reason)"
	} elseif ($view -and $view.result -ne 'pass' -and $view.message) {
		$note = [string]$view.message
	} elseif ($result.status -ne 'passed') {
		$note = "$($result.status): $($result.reason)"
	}
	return [pscustomobject]@{
		Label = $Row.Label
		ReadBack = Get-FoveationReadBack (Join-Path $Dir 'device.log')
		View = if ($view) { [string]$view.result } else { 'not run' }
		P95 = Format-FoveationNumber $frame 'p95_ms' '{0:0.00}'
		Dropped = Format-FoveationNumber $frame 'dropped' '{0}'
		Note = $note
		ViewFailed = ($null -ne $view -and $view.result -eq 'fail')
	}
}

# A row for a setting the sweep did not try.
function New-FoveationSkippedRow {
	param($Row, [string]$Why)
	return [pscustomobject]@{ Label = $Row.Label; ReadBack = '-'; View = 'not run'; P95 = '-'; Dropped = '-'; Note = $Why; ViewFailed = $false }
}

# The sweep's summary as Markdown lines: one table row per setting.
function Format-FoveationSummary {
	param($Rows, [string]$OutDir)
	$lines = @('# Foveation sweep', '',
		'| Setting | MELTDOWN_FOVEATION level read back | view_not_flat | Frame p95 (ms) | Dropped frames | Note |',
		'| --- | --- | --- | --- | --- | --- |')
	foreach ($row in $Rows) {
		$lines += "| $($row.Label) | $(Format-Cell $row.ReadBack) | $($row.View) | $($row.P95) | $($row.Dropped) | $(Format-Cell $row.Note) |"
	}
	$lines += ''
	$lines += "Each setting's reports, screenshots and device log are in its own folder under $OutDir."
	return , $lines
}
