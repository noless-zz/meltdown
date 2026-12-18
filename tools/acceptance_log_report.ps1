<#
Reads the acceptance reports the game echoes to its log (acceptance_report.gd,
DEV-6). Dot-sourced by acceptance_common.ps1. Runs in Windows PowerShell 5.1
and PowerShell 7, so nothing here uses 7-only syntax.

Two forms are read (#1856):
  MELTDOWN_ACCEPTANCE_BEGIN suite=<name> parts=<n>
  MELTDOWN_ACCEPTANCE_PART <i>/<n> <up to 900 characters of compact JSON>
  ...
  MELTDOWN_ACCEPTANCE_END
the game's form since #1856: the parts are joined in their order, whatever
other lines fall between them, and a missing part is named. And the older form,
pretty-printed JSON one log line per JSON line between the markers, which the
game printed before and the tool fixtures still hold.

A log line may carry a prefix (a logcat tag or time), so markers are found
anywhere in the line.
#>

$script:ReportBegin = 'MELTDOWN_ACCEPTANCE_BEGIN'
$script:ReportEnd = 'MELTDOWN_ACCEPTANCE_END'
$script:ReportPart = 'MELTDOWN_ACCEPTANCE_PART'
$script:ReportPartPattern = '^MELTDOWN_ACCEPTANCE_PART (\d+)/(\d+) (.*)$'

# Every report block in the log, in order, as Suite (from the begin line, or
# ''), Text (the JSON, as far as it could be put together) and Problem (why
# the text cannot be the whole report, or $null). A block the log ends inside,
# or that a new begin line cuts off, is returned with its problem.
function Get-ReportBlockInfo {
	param([string[]]$Lines)
	$blocks = New-Object System.Collections.Generic.List[object]
	$current = $null
	foreach ($raw in @($Lines)) {
		$line = ([string]$raw).TrimEnd("`r", "`n")
		$begin = $line.IndexOf($script:ReportBegin)
		if ($begin -ge 0) {
			if ($null -ne $current) {
				$blocks.Add((Complete-ReportBlock $current 'a new report began before its end marker'))
			}
			$current = New-ReportBlock $line.Substring($begin) $begin
			continue
		}
		if ($null -eq $current) {
			continue
		}
		if ($line.IndexOf($script:ReportEnd) -ge 0) {
			$blocks.Add((Complete-ReportBlock $current $null))
			$current = $null
			continue
		}
		$part = $line.IndexOf($script:ReportPart)
		if ($part -ge 0) {
			$match = [regex]::Match($line.Substring($part), $script:ReportPartPattern)
			if ($match.Success) {
				$current.Parts[[int]$match.Groups[1].Value] = $match.Groups[3].Value
				$current.Count = [Math]::Max($current.Count, [int]$match.Groups[2].Value)
			}
			continue
		}
		if ($current.Count -gt 0) {
			# Another line logged while the parts were: not the report's.
			continue
		}
		if ($current.Prefix -gt 0 -and $line.Length -ge $current.Prefix) {
			$line = $line.Substring($current.Prefix)
		}
		$current.Lines.Add($line)
	}
	if ($null -ne $current) {
		$blocks.Add((Complete-ReportBlock $current 'the log ends before its end marker'))
	}
	return , $blocks.ToArray()
}

function New-ReportBlock {
	param([string]$BeginLine, [int]$Prefix)
	$suite = ''
	$count = 0
	foreach ($token in ($BeginLine -split '\s+')) {
		if ($token -match '^suite=(\S+)$') {
			$suite = $Matches[1]
		} elseif ($token -match '^parts=(\d+)$') {
			$count = [int]$Matches[1]
		}
	}
	return @{ Suite = $suite; Count = $count; Prefix = $Prefix; Parts = @{};
		Lines = (New-Object System.Collections.Generic.List[string]) }
}

# The block's text and problem. Parts are joined with nothing between them,
# the older form's lines with newlines.
function Complete-ReportBlock {
	param([hashtable]$Block, $Problem)
	if ($Block.Count -eq 0) {
		return [pscustomobject]@{ Suite = $Block.Suite; Text = ($Block.Lines -join "`n"); Problem = $Problem }
	}
	$missing = New-Object System.Collections.Generic.List[int]
	$text = New-Object System.Text.StringBuilder
	for ($i = 1; $i -le $Block.Count; $i++) {
		if ($Block.Parts.ContainsKey($i)) {
			[void]$text.Append($Block.Parts[$i])
		} else {
			$missing.Add($i)
		}
	}
	if ($missing.Count -gt 0) {
		$gone = "part $(Format-NumberRanges $missing.ToArray()) of $($Block.Count) is missing from the log"
		if ($missing.Count -gt 1) {
			$gone = "parts $(Format-NumberRanges $missing.ToArray()) of $($Block.Count) are missing from the log"
		}
		$Problem = if ($Problem) { "$gone; $Problem" } else { $gone }
	}
	return [pscustomobject]@{ Suite = $Block.Suite; Text = $text.ToString(); Problem = $Problem }
}

# "3, 7-9, 12" for 3, 7, 8, 9, 12 (sorted).
function Format-NumberRanges {
	param([int[]]$Numbers)
	$ranges = @()
	$i = 0
	while ($i -lt $Numbers.Count) {
		$j = $i
		while ($j + 1 -lt $Numbers.Count -and $Numbers[$j + 1] -eq $Numbers[$j] + 1) {
			$j++
		}
		$ranges += $(if ($j -gt $i) { "$($Numbers[$i])-$($Numbers[$j])" } else { "$($Numbers[$i])" })
		$i = $j + 1
	}
	return ($ranges -join ', ')
}

# The JSON text of every report block in the log, in order.
function Get-ReportBlocks {
	param([string[]]$Lines)
	return , @(Get-ReportBlockInfo $Lines | ForEach-Object { $_.Text })
}

# Each block as its report, or as Suite and Why when it cannot be read: Reports
# and Unread, both in log order.
function Read-LoggedReports {
	param([string[]]$Lines)
	$reports = @()
	$unread = @()
	foreach ($block in (Get-ReportBlockInfo $Lines)) {
		$why = $block.Problem
		$report = $null
		if (-not $why) {
			try {
				$report = $block.Text | ConvertFrom-Json
			} catch {
				$why = "it is not valid JSON ($(($_.Exception.Message -split "`n")[0].Trim()))"
			}
		}
		if ($null -ne $report -and -not $report.PSObject.Properties['steps']) {
			$why = 'it has no steps field'
		}
		if ($why) {
			$unread += [pscustomobject]@{ Suite = [string]$block.Suite; Why = $why }
		} else {
			$reports += $report
		}
	}
	return [pscustomobject]@{ Reports = $reports; Unread = $unread }
}

# Parses the report blocks. Blocks that cannot be read are skipped and counted
# in $Problems, so a cut-off log cannot pass for a report.
function ConvertFrom-ReportBlocks {
	param([string[]]$Lines, [System.Collections.Generic.List[string]]$Problems)
	$logged = Read-LoggedReports $Lines
	foreach ($entry in $logged.Unread) {
		$name = if ($entry.Suite) { "the $($entry.Suite) report" } else { 'a report' }
		$Problems.Add("$name in the log could not be read: $($entry.Why)")
	}
	return , @($logged.Reports)
}

# Takes the ` (skipped: <check>, ...)` note after a passing result (#2650,
# acceptance_report.gd) out of a step line's rest, so that what follows reads as
# before it existed. Returns Rest, and Checks with the names (none for an older game).
function Split-SkippedNote {
	param([string]$Rest)
	$match = [regex]::Match($Rest, '^\s*pass( \(skipped: ([^)]*)\))')
	if (-not $match.Success) {
		return [pscustomobject]@{ Rest = $Rest; Checks = @() }
	}
	$note = $match.Groups[1]
	return [pscustomobject]@{ Rest = $Rest.Remove($note.Index, $note.Length); Checks = @($match.Groups[2].Value -split ',\s*') }
}

# A step's result with its skipped checks: "pass (skipped: rock_soften)". Only a
# pass gets the note, as in the game's log line.
function Format-StepResult {
	param([string]$Result, $SkippedChecks)
	if ($Result -eq 'pass' -and $SkippedChecks) {
		return "$Result (skipped: $(@($SkippedChecks) -join ', '))"
	}
	return $Result
}

# "108 passed, 3 of them with a check skipped" for a suite's steps; a report from
# before the skipped_checks field (#2650) reads as "108 passed".
function Format-PassedCount {
	param($Steps)
	$passed = @($Steps | Where-Object { $_.result -eq 'pass' })
	$partly = @($passed | Where-Object { $_.skipped_checks }).Count
	if ($partly -gt 0) {
		return "$($passed.Count) passed, $partly of them with a check skipped"
	}
	return "$($passed.Count) passed"
}

# What the step lines of $Suite say (acceptance_runner.gd, `suite=` from #1444):
# each step once, with its result, or "no result" when only its start was seen.
function Get-LoggedSteps {
	param([string[]]$Lines, [string]$Suite)
	$steps = New-Object System.Collections.Generic.List[object]
	foreach ($raw in @($Lines)) {
		$match = [regex]::Match([string]$raw, 'Meltdown: acceptance: step (\S+)(.*)$')
		if (-not $match.Success) {
			continue
		}
		$note = Split-SkippedNote $match.Groups[2].Value
		$rest = $note.Rest
		$message = 'from the log line only'
		$paren = $rest.IndexOf('(')
		if ($paren -ge 0) {
			$message = $rest.Substring($paren + 1).TrimEnd().TrimEnd(')')
			$rest = $rest.Substring(0, $paren)
		}
		$result = $null
		$named = $null
		foreach ($token in ($rest.Trim() -split '\s+')) {
			if ($token -in @('pass', 'fail', 'skipped')) {
				$result = $token
			} elseif ($token -match '^suite=(\S+)$') {
				$named = $Matches[1]
			}
		}
		if ($named -ne $Suite) {
			continue
		}
		$id = $match.Groups[1].Value
		for ($i = $steps.Count - 1; $i -ge 0; $i--) {
			if ($steps[$i].id -eq $id -and $steps[$i].result -eq 'no result') {
				$steps.RemoveAt($i)
				break
			}
		}
		if ($result) {
			$steps.Add([pscustomobject]@{ id = $id; result = $result; message = $message; skipped_checks = $note.Checks })
		} else {
			$steps.Add([pscustomobject]@{ id = $id; result = 'no result'; message = 'started; no end line in the log' })
		}
	}
	return , $steps.ToArray()
}
