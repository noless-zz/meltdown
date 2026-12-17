<#
Copies the pictures the suites' steps saved on the headset (#2533, DEV-6). The
game writes them under its own storage, `files/acceptance/<folder>/*.png`
(AcceptanceScreenshots, and checks such as base_station_signs), and the next run
clears that folder, so they are copied to `<OutDir>/pictures/<folder>/` before
then, with the same names. Dot-sourced by acceptance_recover.ps1. Runs in Windows
PowerShell 5.1 and PowerShell 7.

A run whose steps saved no picture has no folder to copy: that is not a problem.
A picture that cannot be copied is a warning, not a failed run, since the
pictures show what the steps saw and do not decide their results.
#>

# PNG files start with these eight bytes.
$script:PngSignature = [byte[]](0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A)

# The names in one folder of the game's storage, or $null when it cannot be
# listed (no folder: nothing was saved there). `-p` marks folders with '/'.
function Get-StorageNames {
	param([string]$Package, [string]$Folder, [switch]$Folders)
	$lsArgs = if ($Folders) { @('-p', $Folder) } else { @($Folder) }
	$listing = Invoke-Device (@('shell', 'run-as', $Package, 'ls') + $lsArgs)
	if (-not $listing.Ok) {
		return $null
	}
	return @($listing.Text -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}

# One file from the game's storage into $Path, byte for byte. adb's output goes
# through a stream, not PowerShell's pipeline, which would change the bytes into
# text. Returns $null when it was copied, else why not.
function Copy-StorageFile {
	param([string]$Package, [string]$Remote, [string]$Path)
	$info = New-Object System.Diagnostics.ProcessStartInfo
	$info.FileName = (Get-Command adb).Path
	$info.Arguments = "-s $script:serial exec-out run-as $Package cat $Remote"
	$info.UseShellExecute = $false
	$info.RedirectStandardOutput = $true
	$info.RedirectStandardError = $true
	$info.CreateNoWindow = $true
	$process = [System.Diagnostics.Process]::Start($info)
	# Read while adb writes, so a full stderr pipe cannot hold adb up.
	$errors = $process.StandardError.ReadToEndAsync()
	$file = [System.IO.File]::Create($Path)
	try {
		$process.StandardOutput.BaseStream.CopyTo($file)
	} finally {
		$file.Dispose()
	}
	$process.WaitForExit()
	$why = $null
	if ($process.ExitCode -ne 0) {
		$why = "adb exit $($process.ExitCode): $(Format-Cell $errors.Result)"
	} elseif (-not (Test-PngFile $Path)) {
		$why = 'what came back is not a PNG'
	}
	if ($why) {
		Remove-Item -LiteralPath $Path -ErrorAction SilentlyContinue
	}
	return $why
}

function Test-PngFile {
	param([string]$Path)
	$bytes = [System.IO.File]::ReadAllBytes($Path)
	if ($bytes.Length -lt $script:PngSignature.Length) {
		return $false
	}
	for ($i = 0; $i -lt $script:PngSignature.Length; $i++) {
		if ($bytes[$i] -ne $script:PngSignature[$i]) {
			return $false
		}
	}
	return $true
}

# The step a picture belongs to: pictures are `<step>_<tick or name>.png`, so the
# longest step id the name starts with, among the steps of the folder's suite,
# else among every suite's steps (a check may save into a folder of its own).
function Find-PictureStep {
	param($Reports, [string]$Folder, [string]$Name)
	$own = Find-LongestStep -Reports @($Reports | Where-Object { [string]$_.suite -eq $Folder }) -Name $Name
	if ($own) {
		return $own
	}
	return (Find-LongestStep -Reports $Reports -Name $Name)
}

# `base_layout` and `base_layout_frames` are both step ids: the longest one wins.
function Find-LongestStep {
	param($Reports, [string]$Name)
	$best = $null
	foreach ($report in @($Reports)) {
		foreach ($step in @($report.steps)) {
			$id = [string]$step.id
			if ($id -and $Name.StartsWith("${id}_") -and (-not $best -or $id.Length -gt ([string]$best.id).Length)) {
				$best = $step
			}
		}
	}
	return $best
}

# Copies every picture under files/acceptance/<folder>/ to $OutDir/pictures/<folder>/
# and names them on their steps (a `pictures` list of paths under $OutDir, which
# the result table shows). Returns Copied (paths), Loose (pictures no step's id
# names) and Problems (pictures that could not be copied).
function Copy-HeadsetPictures {
	param([string]$Package, [string]$OutDir, $Reports)
	$done = [pscustomobject]@{ Copied = @(); Loose = @(); Problems = @() }
	$top = Get-StorageNames -Package $Package -Folder $script:StorageDir -Folders
	if ($null -eq $top) {
		return $done
	}
	# Every entry but the reports is tried as a folder, so an `ls` that does not mark
	# folders still finds them; listing a file prints its path, which no name matches.
	$folders = @($top | ForEach-Object { $_.TrimEnd('/') } | Where-Object { $_ -match '^[\w.-]+$' -and $_ -notmatch '\.json$' })
	foreach ($folder in $folders) {
		$names = @(Get-StorageNames -Package $Package -Folder "$($script:StorageDir)/$folder" | Where-Object { $_ -match '^[\w.-]+\.png$' })
		if ($names.Count -eq 0) {
			continue
		}
		$dir = Join-Path (Join-Path $OutDir 'pictures') $folder
		New-Item -ItemType Directory -Force -Path $dir | Out-Null
		foreach ($name in $names) {
			$why = Copy-StorageFile -Package $Package -Remote "$($script:StorageDir)/$folder/$name" -Path (Join-Path $dir $name)
			if ($why) {
				$done.Problems += "picture $folder/$name could not be copied from the headset ($why)"
				continue
			}
			$relative = "pictures/$folder/$name"
			$done.Copied += $relative
			$step = Find-PictureStep -Reports $Reports -Folder $folder -Name $name
			if ($step) {
				$list = @()
				if ($step.PSObject.Properties['pictures']) {
					$list = @($step.pictures)
				}
				$step | Add-Member -Force -NotePropertyName pictures -NotePropertyValue ($list + $relative)
			} else {
				$done.Loose += $relative
			}
		}
	}
	return $done
}

# The summary's lines for the pictures: how many and where, and the ones no step names.
function Format-PictureLines {
	param($Done, [string]$OutDir)
	if ($Done.Copied.Count -eq 0) {
		return , @()
	}
	$lines = @("Pictures: $($Done.Copied.Count) copied from the headset to $(Join-Path $OutDir 'pictures').")
	if ($Done.Loose.Count -gt 0) {
		$lines += "Pictures no step names: $($Done.Loose -join ', ')."
	}
	return , $lines
}
