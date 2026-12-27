<#
Puts the real Git LFS media in place before a run from source, and names what
is still a pointer (#3158, ARC-5). Dot-sourced by simulator_acceptance.ps1. Runs
in Windows PowerShell 5.1 and PowerShell 7, so nothing here uses 7-only syntax.

The headset job checks the same folder out without LFS just before. Git then sees
unchanged files at the simulator job's checkout and leaves the pointers, although
the objects were fetched. The game starts on them, silent and grey, and prints an
error for each file it cannot read.
#>

$script:PointerStart = 'version https://git-lfs.github.com/spec/'

# Runs git in $Folder. Returns Code (-1 when it could not run or ran out of
# time), Lines (its output) and Why (its last error line).
function Invoke-MediaGit {
	param([string]$Folder, [string[]]$Arguments, [int]$TimeoutSeconds)
	$outFile = [IO.Path]::GetTempFileName()
	$errorFile = [IO.Path]::GetTempFileName()
	try {
		$git = Start-Process -FilePath 'git' -ArgumentList $Arguments -WorkingDirectory $Folder -NoNewWindow -PassThru `
			-RedirectStandardOutput $outFile -RedirectStandardError $errorFile
		# Holding the handle keeps ExitCode readable after the process ends (5.1).
		$null = $git.Handle
		if (-not $git.WaitForExit($TimeoutSeconds * 1000)) {
			Stop-Process -Id $git.Id -Force -ErrorAction SilentlyContinue
			return [pscustomobject]@{ Code = -1; Lines = @(); Why = "no answer within $TimeoutSeconds s" }
		}
		$git.WaitForExit()
		$said = @(Get-Content -Encoding UTF8 -LiteralPath $errorFile | Where-Object { $_.Trim() })
		$why = if ($said.Count -gt 0) { $said[-1].Trim() } else { "exit code $($git.ExitCode)" }
		return [pscustomobject]@{ Code = $git.ExitCode; Lines = @(Get-Content -Encoding UTF8 -LiteralPath $outFile); Why = $why }
	} catch {
		return [pscustomobject]@{ Code = -1; Lines = @(); Why = $_.Exception.Message }
	} finally {
		Remove-Item -LiteralPath $outFile, $errorFile -Force -ErrorAction SilentlyContinue
	}
}

function Test-LfsPointer {
	param([string]$Path)
	if (-not [IO.File]::Exists($Path)) {
		return $false
	}
	$stream = [IO.File]::OpenRead($Path)
	try {
		$buffer = New-Object byte[] $script:PointerStart.Length
		$read = $stream.Read($buffer, 0, $buffer.Length)
		return [Text.Encoding]::ASCII.GetString($buffer, 0, $read) -ceq $script:PointerStart
	} finally {
		$stream.Dispose()
	}
}

# Checks the LFS files under $ProjectDir out and fetches what is missing.
# Returns '' when every one holds its real content, else why the run cannot go on.
function Restore-MediaFiles {
	param([string]$ProjectDir, [int]$PullSeconds = 900)
	# Nobody is there to answer a question about a password.
	$env:GIT_TERMINAL_PROMPT = '0'
	$env:GCM_INTERACTIVE = 'never'
	$folder = (Resolve-Path -LiteralPath $ProjectDir).Path
	# Asked of git itself, which answers without git-lfs installed.
	$listed = Invoke-MediaGit $folder @('-c', 'core.quotepath=off', 'ls-files', ':(attr:filter=lfs)') 60
	if ($listed.Code -ne 0) {
		return "the Git LFS files could not be listed, so the game may lack its sounds and pictures: $($listed.Why)"
	}
	$media = @($listed.Lines | Where-Object { $_ })
	$git = Invoke-MediaGit $folder @('lfs', 'checkout') 300
	$tried = 'git lfs checkout'
	$pointers = @($media | Where-Object { Test-LfsPointer (Join-Path $folder $_) })
	if ($pointers.Count -gt 0) {
		Write-Host "$($pointers.Count) media files are still Git LFS pointers; fetching them..."
		$git = Invoke-MediaGit $folder @('lfs', 'pull') $PullSeconds
		$tried = 'git lfs pull'
		$pointers = @($media | Where-Object { Test-LfsPointer (Join-Path $folder $_) })
	}
	if ($pointers.Count -eq 0) {
		Write-Host "Git LFS: all $($media.Count) media files are in place."
		return ''
	}
	$reason = "$($pointers.Count) of $($media.Count) media files are still Git LFS pointers, the first is $($pointers[0])"
	if ($git.Code -ne 0) {
		$reason += " ($($tried): $($git.Why))"
	}
	return "$reason. The game was not started"
}
