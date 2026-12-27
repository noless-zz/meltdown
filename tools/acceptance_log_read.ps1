<#
Reads the log a game wrote line by line (#3158, DEV-6). Dot-sourced by
simulator_acceptance.ps1. Runs in Windows PowerShell 5.1 and PowerShell 7, so
nothing here uses 7-only syntax.

A game that prints an error every frame leaves a log of over a gigabyte. Read
whole, that takes the job's memory and hours, and the verdict in it is lost. So
only the lines the verdict needs are kept. The loop does as little as it can for
each other line, and calls no function: 20 million of them pass through it.
#>

# How many different error lines are counted at once.
$script:ErrorKinds = 2000

# Returns Lines (the reports, for ConvertFrom-ReportBlocks, and the exit line,
# for Get-AcceptanceExitCode) and Note: '' for a log up to $LargeBytes, else its
# size and its most frequent error line.
function Read-AcceptanceLog {
	param([string]$Path, [long]$LargeBytes)
	$kept = New-Object System.Collections.Generic.List[string]
	$counts = New-Object 'System.Collections.Generic.Dictionary[string,int]' ([StringComparer]::Ordinal)
	# The game may still hold the file when it was stopped a moment ago.
	$stream = New-Object System.IO.FileStream($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
	$reader = New-Object System.IO.StreamReader($stream, [Text.Encoding]::UTF8)
	$bytes = $stream.Length
	$large = $bytes -gt $LargeBytes
	$total = 0
	# Inside a report of the older form, whose JSON lines carry no marker.
	$whole = $false
	try {
		while ($null -ne ($line = $reader.ReadLine())) {
			$total++
			if ($line.Contains('MELTDOWN_ACCEPTANCE_')) {
				$kept.Add($line)
				$whole = $line.Contains('MELTDOWN_ACCEPTANCE_BEGIN') -and $line -notmatch '\sparts=[1-9]'
			} elseif ($whole -or $line.Contains('Meltdown: acceptance: exit ')) {
				$kept.Add($line)
			} elseif ($large -and $line.Contains('ERROR:')) {
				$key = $line.Trim()
				if ($key.Length -gt 200) {
					$key = $key.Substring(0, 200) + '...'
				}
				$seen = 0
				$null = $counts.TryGetValue($key, [ref]$seen)
				$counts[$key] = $seen + 1
				if ($counts.Count -gt $script:ErrorKinds) {
					Remove-RareErrors $counts
				}
			}
		}
	} finally {
		$reader.Dispose()
	}
	$note = ''
	if ($large) {
		$note = Format-LargeLogNote $bytes $total $counts
	}
	return [pscustomobject]@{ Lines = $kept.ToArray(); Note = $note }
}

# Error lines that each hold another number would fill the memory after all. The
# rare ones go until half are left; a line printed every frame stays or returns.
function Remove-RareErrors {
	param([System.Collections.Generic.Dictionary[string,int]]$Counts)
	$limit = 1
	while ($Counts.Count -gt $script:ErrorKinds / 2) {
		foreach ($key in @($Counts.Keys)) {
			if ($Counts[$key] -le $limit) {
				$null = $Counts.Remove($key)
			}
		}
		$limit *= 2
	}
}

function Format-LargeLogNote {
	param([long]$Bytes, [long]$Total, [System.Collections.Generic.Dictionary[string,int]]$Counts)
	$most = ''
	$times = 0
	foreach ($entry in $Counts.GetEnumerator()) {
		if ($entry.Value -gt $times) {
			$most = $entry.Key
			$times = $entry.Value
		}
	}
	# The same digits whatever the PC's language.
	$plain = [Globalization.CultureInfo]::InvariantCulture
	$note = [string]::Format($plain, 'godot.log is very large ({0:N0} MB, {1:N0} lines)', $Bytes / 1MB, $Total)
	if ($times -eq 0) {
		return "$note, with no error line in it"
	}
	return $note + [string]::Format($plain, ', its most frequent error line, {0:N0} times: {1}', $times, $most)
}
