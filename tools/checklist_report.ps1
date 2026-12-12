<#
Helpers for tools/pull_checklist.ps1 (#1563, DEV-6): read a checklist results
file and its spoken notes from a folder on the PC and write the Markdown report.
Dot-sourced. Runs in Windows PowerShell 5.1 (the owner's PC) and PowerShell 7
(the test on Linux), so nothing here uses 7-only syntax. Nothing here touches
the network.

A note is named `<checklist>_<step>_<YYYYMMDDTHHMMSSZ>.wav` by the game
(game/meta/checklist_store.gd), and the results file names each step's note in
its `note` field (game/meta/checklist_session.gd).
#>

$script:Utf8 = New-Object System.Text.UTF8Encoding($false)
$script:NotePattern = '^(?<checklist>[A-Za-z0-9]+)_(?<step>.+)_(?<stamp>\d{8}T\d{6}Z)\.wav$'

# The length of the WAV at `Path` in seconds, or $null when its header cannot be
# read. Reads the `fmt ` byte rate and the `data` size; skips other chunks.
function Get-WavSeconds {
	param([string]$Path)
	$bytes = [IO.File]::ReadAllBytes($Path)
	if ($bytes.Length -lt 12 -or [Text.Encoding]::ASCII.GetString($bytes, 0, 4) -ne 'RIFF' -or [Text.Encoding]::ASCII.GetString($bytes, 8, 4) -ne 'WAVE') {
		return $null
	}
	$byteRate = 0
	$offset = 12
	while ($offset + 8 -le $bytes.Length) {
		$id = [Text.Encoding]::ASCII.GetString($bytes, $offset, 4)
		$size = [BitConverter]::ToUInt32($bytes, $offset + 4)
		if ($id -eq 'fmt ' -and $offset + 20 -le $bytes.Length) {
			$byteRate = [BitConverter]::ToUInt32($bytes, $offset + 16)
		} elseif ($id -eq 'data') {
			if ($byteRate -le 0) {
				return $null
			}
			# A recording cut short has less data than its header says.
			$available = [Math]::Min([double]$size, [double]($bytes.Length - $offset - 8))
			return $available / $byteRate
		}
		# Chunks are padded to an even size.
		$offset += 8 + $size + ($size % 2)
	}
	return $null
}

# "12.4 s" for a note's length, or its size when the header cannot be read.
function Format-NoteLength {
	param([string]$Path)
	$seconds = Get-WavSeconds -Path $Path
	if ($null -eq $seconds) {
		return ('{0} bytes, length unreadable' -f (Get-Item -LiteralPath $Path).Length)
	}
	return ([string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0:0.0} s', $seconds))
}

# The checklist and step a note's file name gives, or $null for another name.
function Split-NoteName {
	param([string]$Name)
	$match = [regex]::Match($Name, $script:NotePattern)
	if (-not $match.Success) {
		return $null
	}
	return [pscustomobject]@{ Checklist = $match.Groups['checklist'].Value; Step = $match.Groups['step'].Value }
}

# The local transcriber, or $null: whisper.cpp's command line program and a
# model file. The program is `-Program` if given, else `whisper-cli` or
# `whisper-cpp` on PATH; the model is `-Model` if given, else
# MELTDOWN_WHISPER_MODEL, else the first `ggml-*.bin` beside the program or in
# its `models` folder. Nothing is downloaded: without both, notes are listed only.
function Find-Transcriber {
	param([string]$Program = '', [string]$Model = '')
	$command = $null
	if ($Program) {
		$command = Get-Command $Program -ErrorAction SilentlyContinue | Select-Object -First 1
	} else {
		foreach ($name in @('whisper-cli', 'whisper-cpp')) {
			$command = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
			if ($command) {
				break
			}
		}
	}
	if (-not $command) {
		return $null
	}
	$path = $command.Source
	if (-not $Model) {
		$Model = [string]$env:MELTDOWN_WHISPER_MODEL
	}
	if (-not $Model) {
		$folder = Split-Path -Parent $path
		foreach ($place in @($folder, (Join-Path $folder 'models'))) {
			if (Test-Path -LiteralPath $place -PathType Container) {
				$found = Get-ChildItem -LiteralPath $place -Filter 'ggml-*.bin' -File | Sort-Object Name | Select-Object -First 1
				if ($found) {
					$Model = $found.FullName
					break
				}
			}
		}
	}
	if (-not $Model -or -not (Test-Path -LiteralPath $Model -PathType Leaf)) {
		return $null
	}
	return [pscustomobject]@{ Program = $path; Model = $Model; Name = (Split-Path -Leaf $path) }
}

# The text of the note at `Path` as one line, or a line saying why there is none.
function Get-NoteText {
	param($Transcriber, [string]$Path)
	$previous = $ErrorActionPreference
	$ErrorActionPreference = 'Continue'
	$program = $Transcriber.Program
	try {
		# -nt: no timestamps, -np: only the text; -l auto: the owner may speak Hebrew or English.
		$lines = & $program -m $Transcriber.Model -f $Path -l auto -nt -np 2>$null | ForEach-Object { "$_".Trim() }
		$ok = ($LASTEXITCODE -eq 0)
	} catch {
		$ok = $false
	} finally {
		$ErrorActionPreference = $previous
	}
	$text = (@($lines) | Where-Object { $_ }) -join ' '
	if (-not $ok) {
		return '(transcription failed)'
	}
	if (-not $text) {
		return '(nothing heard)'
	}
	return $text
}

# The note lines for one note file under a step, indented to sit inside the step's list item.
function Format-NoteLines {
	param([string]$Folder, [string]$Name, $Transcriber, [string]$Indent)
	$path = Join-Path $Folder $Name
	$lines = @(('{0}- Spoken note: `{1}` ({2})' -f $Indent, $Name, (Format-NoteLength -Path $path)))
	if ($Transcriber) {
		$lines += ('{0}  > {1}' -f $Indent, (Get-NoteText -Transcriber $Transcriber -Path $path))
	}
	return $lines
}

# "pass", "fail, too dark", "tbd" or "open" for a step entry of the results
# file; a format 1 `skip` reads as tbd, as the game reads it.
function Format-StepMark {
	param($Step)
	$mark = [string]$Step.mark
	if (-not $mark) {
		return 'open'
	}
	if ($mark -eq 'skip') {
		$mark = 'tbd'
	}
	$remark = [string]$Step.remark
	if ($remark) {
		return "$mark, $remark"
	}
	return $mark
}

# How many steps are pass, fail, tbd and open, counted from the steps rather
# than read from the file's `counts`, so a format 1 file (before #2227) reads
# the same way: its `skip` was the mark TBD replaced, and the game loads it as tbd.
function Get-MarkCounts {
	param($Steps)
	$counts = [ordered]@{ pass = 0; fail = 0; tbd = 0; open = 0 }
	foreach ($step in $Steps) {
		$mark = [string]$step.mark
		if ($mark -eq 'skip') {
			$mark = 'tbd'
		}
		if (-not $mark -or -not $counts.Contains($mark)) {
			$mark = 'open'
		}
		$counts[$mark] += 1
	}
	return $counts
}

# The Markdown report of the results file in `Folder` with the note files
# beside it: each step with its mark, the notes found for it under it, and any
# note that matches no step of the checklist at the end. `Source` says where
# the files came from.
function Format-ChecklistReport {
	param([string]$Folder, [string]$ResultsName, $Transcriber, [string]$Source)
	$results = Get-Content -Raw -Encoding UTF8 -LiteralPath (Join-Path $Folder $ResultsName) | ConvertFrom-Json
	$checklist = [string]$results.checklist
	$steps = @($results.steps)
	$noteNames = @(Get-ChildItem -LiteralPath $Folder -Filter '*.wav' -File | Sort-Object Name | ForEach-Object { $_.Name })
	$stepIds = @($steps | ForEach-Object { [string]$_.id })

	# Each note goes under the step whose `note` names it, else the step its name gives.
	$byStep = @{}
	$unmatched = @()
	foreach ($name in $noteNames) {
		$owner = $steps | Where-Object { [string]$_.note -eq $name } | Select-Object -First 1
		$id = $null
		if ($owner) {
			$id = [string]$owner.id
		} else {
			$parts = Split-NoteName -Name $name
			if ($parts -and $parts.Checklist -eq $checklist -and $stepIds -contains $parts.Step) {
				$id = $parts.Step
			}
		}
		if ($null -eq $id) {
			$unmatched += $name
			continue
		}
		if (-not $byStep.ContainsKey($id)) {
			$byStep[$id] = @()
		}
		$byStep[$id] += $name
	}

	$counts = Get-MarkCounts -Steps $steps
	$lines = @("# $($results.title): results", '')
	$lines += ('Build `{0}`, started {1}, last mark {2}. Pulled from {3}.' -f $results.build, $results.started, $results.updated, $Source)
	$lines += ('Passed {0}, failed {1}, TBD {2}, open {3}.' -f $counts.pass, $counts.fail, $counts.tbd, $counts.open)
	if ($noteNames.Count -eq 0) {
		$lines += 'Spoken notes: none.'
	} elseif ($Transcriber) {
		$lines += ('Spoken notes: {0}, transcribed on this PC with {1} ({2}).' -f $noteNames.Count, $Transcriber.Name, (Split-Path -Leaf $Transcriber.Model))
	} else {
		$lines += ('Spoken notes: {0}, listed only: no local transcriber found (whisper-cli and a ggml model; see tools/pull_checklist.ps1).' -f $noteNames.Count)
	}
	if ($results.issue) {
		$lines += "Results belong on issue #$($results.issue)."
	}
	$part = $null
	$number = 0
	foreach ($step in $steps) {
		if ([string]$step.part -ne $part) {
			$part = [string]$step.part
			$lines += @('', "## $part", '')
		}
		$number += 1
		$lines += ('{0}. **{1}** (`{2}`): {3}' -f $number, $step.do, $step.id, (Format-StepMark -Step $step))
		if ($byStep.ContainsKey([string]$step.id)) {
			foreach ($name in $byStep[[string]$step.id]) {
				$lines += Format-NoteLines -Folder $Folder -Name $name -Transcriber $Transcriber -Indent '   '
			}
		}
		$named = [string]$step.note
		if ($named -and $noteNames -notcontains $named) {
			$lines += ('   - Spoken note: `{0}` (not found on the headset)' -f $named)
		}
	}
	if ($unmatched.Count -gt 0) {
		$lines += @('', '## Notes without a step', '', "These notes name no step of checklist ``$checklist``; kept so nothing is lost.", '')
		foreach ($name in $unmatched) {
			$lines += Format-NoteLines -Folder $Folder -Name $name -Transcriber $Transcriber -Indent ''
		}
	}
	$lines += ''
	return ($lines -join "`n")
}
