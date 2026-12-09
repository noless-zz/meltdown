# Stop-Run and the install step of device_acceptance.ps1 (#154), dot-sourced by it so
# the entry point stays short (#2028). Both read the entry point's parameters and
# variables ($OutDir, $asked, $Record, $releaseUrl, ...) from its scope.

# Writes result.json and the job summary, then ends the whole run: an `exit` here,
# inside a function, leaves device_acceptance.ps1 itself.
function Stop-Run {
	param([string]$Status, [string]$Reason, $Reports, [string[]]$Table)
	$extra = $null
	if ($Record) {
		$extra = @{ recorded = $true; clips = @($script:recordDone.Clips | ForEach-Object { $_.Path }) }
	}
	Write-RunResult -OutDir $OutDir -Target 'headset' -Status $Status -Reason $Reason -Reports $Reports -Extra $extra
	$lines = @('### Device acceptance: headset', '', "${asked}: **$Status**. $Reason")
	if ($Table) {
		$lines += ''
		$lines += $Table
	}
	foreach ($line in @($script:recordDone.Lines)) {
		$lines += ''
		$lines += $line
	}
	foreach ($warning in @($script:recordDone.Warnings)) {
		$script:warnings.Add($warning)
	}
	foreach ($warning in $script:warnings) {
		$lines += ''
		$lines += "Warning: $warning"
		Write-Host "::warning title=Device acceptance::$warning"
	}
	Write-JobSummary $lines
	if ($Status -eq 'skipped') {
		Write-Host "::notice title=Device acceptance skipped::$Reason"
		exit 0
	}
	if ($Status -eq 'failed') {
		Write-Host "::error title=Device acceptance failed::$Reason"
		exit 1
	}
	exit 0
}

# 2. The newest main build, unless the headset already holds it (#1437): only
# the release's checksum is read first. Any doubt installs.
function Install-ReleaseBuild {
	$forceInstall = Test-ForceInstall ([bool]$Force)
	$expected = Get-ReleaseChecksum -ReleaseUrl $releaseUrl -LocalDir $env:MELTDOWN_APK_DIR -Name $apkName
	$current = $false
	if (-not $forceInstall -and $expected -and (Wait-Device)) {
		$current = Test-HeadsetHasBuild -Serial $script:serial -Expected $expected
	}
	if ($current) {
		Write-Host (Format-SkipLine -Serial $script:serial -Checksum $expected)
	} else {
		if ($forceInstall) {
			Write-Host 'Installing whatever the headset holds (-Force or MELTDOWN_FORCE_INSTALL=1).'
		}
		# Checked against its checksum, and kept for a rerun (see Get-CachedApk).
		$apk = Get-CachedApk -Expected $expected -ReleaseUrl $releaseUrl -LocalDir $env:MELTDOWN_APK_DIR -Name $apkName
		if ($apk.Problem) {
			Stop-Run 'failed' $apk.Problem
		}

		# 3. Install over the existing copy, after the headset answers on adb. A
		# failure with no reason or with the headset gone is waited out and retried
		# (#210, #589); see Install-Apk.
		$install = Install-Apk -Path $apk.Path
		if (-not $install.Ok) {
			Write-Host $install.Text
			Stop-Run 'failed' "Install failed on ${script:serial}: $(Get-InstallFailureReason $install.Text). By hand: adb -s $script:serial install -r `"$($apk.Path)`""
		}
		Write-Host 'Installed.'
	}
}
