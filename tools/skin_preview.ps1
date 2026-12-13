<#
.SYNOPSIS
Opens a skin pack in the game's skin preview scene on this PC (#1866, SKN-5;
the scene is #1815 and #1816).

.DESCRIPTION
Runs `godot --path game res://view/skin_preview.tscn -- --skin=<Pack>
--skin-root=<Root>` from the repository. First it imports the project
(`godot --headless --path game --import`) when that is needed: on a clone
that was never imported (no `game\.godot` folder), and again when a file
under `game` changed since its last import, as after a pull (#2280). Without
the import the preview opened as a plain grey window. Right and Left step through the views,
E switches the lighting, T compares with `default`, P hides the pass / fail
panel; docs\skins.md has the rest. Needs Godot 4 on the PATH, or its program
given with -Godot. By hand:
  powershell -ExecutionPolicy Bypass -File tools\skin_preview.ps1 rock1 -Root $HOME\skins

.PARAMETER Pack
The pack's id (its folder name).

.PARAMETER Root
The folder that holds the pack's folder; left out, the pack is looked for in
the build and then in the game's storage, as on the headset.

.PARAMETER Godot
The Godot 4 program; `godot` on the PATH when left out.
#>
[CmdletBinding()]
param(
	[Parameter(Mandatory = $true, Position = 0)]
	[string]$Pack,
	[string]$Root = '',
	[string]$Godot = 'godot'
)

$ErrorActionPreference = 'Stop'

if (-not (Get-Command $Godot -ErrorAction SilentlyContinue)) {
	Write-Host "Missing required tool: Godot 4 ($Godot); put it on the PATH or name it with -Godot" -ForegroundColor Red
	exit 1
}
$project = [IO.Path]::GetFullPath([IO.Path]::Combine($PSScriptRoot, '..', 'game'))
$imported = Join-Path $project '.godot'
# Written after an import this script ran; a newer file under game means a pull changed it.
$stamp = Join-Path $imported 'skin_preview_imported'
# Godot writes this list of script classes during the import; without it the scene's scripts do not load.
$classes = Join-Path $imported 'global_script_class_cache.cfg'

# One command line for Start-Process, which joins its arguments without quoting them.
function Join-Arguments([string[]]$Items) {
	return ($Items | ForEach-Object { if ($_ -match '\s') { "`"$_`"" } else { $_ } }) -join ' '
}

# Runs Godot and waits for it, also for the windowed Windows program that & would leave running.
function Invoke-Godot([string[]]$Items, [string]$Log = '') {
	$options = @{ FilePath = $Godot; ArgumentList = (Join-Arguments $Items); Wait = $true; PassThru = $true; NoNewWindow = $true }
	if ($Log) {
		$options['RedirectStandardOutput'] = $Log
		$options['RedirectStandardError'] = "$Log.err"
	}
	return (Start-Process @options).ExitCode
}

function Test-NeedsImport {
	if (-not (Test-Path -LiteralPath $classes -PathType Leaf)) { return $true }
	if (-not (Test-Path -LiteralPath $stamp -PathType Leaf)) { return $true }
	$since = (Get-Item -LiteralPath $stamp).LastWriteTimeUtc
	$newer = Get-ChildItem -LiteralPath $project -Recurse -File -Force -ErrorAction SilentlyContinue |
		Where-Object { -not $_.FullName.StartsWith($imported, [StringComparison]::OrdinalIgnoreCase) -and
			$_.LastWriteTimeUtc -gt $since } |
		Select-Object -First 1
	return $null -ne $newer
}

$arguments = @('--path', $project, 'res://view/skin_preview.tscn', '--', "--skin=$Pack")
if ($Root) {
	if (-not (Test-Path -LiteralPath (Join-Path $Root $Pack) -PathType Container)) {
		Write-Host "No pack folder $Pack in $Root" -ForegroundColor Red
		exit 1
	}
	$arguments += "--skin-root=$((Resolve-Path -LiteralPath $Root).Path)"
}

if (Test-NeedsImport) {
	Write-Host 'Importing the game project first (needed once, and after a pull); this takes a minute or two.'
	$log = Join-Path ([IO.Path]::GetTempPath()) 'meltdown_skin_preview_import.log'
	$code = Invoke-Godot @('--headless', '--path', $project, '--import') $log
	if ($code -ne 0 -or -not (Test-Path -LiteralPath $classes -PathType Leaf)) {
		Write-Host "The preview cannot start: importing the game project failed (exit $code); Godot's output is in $log" -ForegroundColor Red
		exit 1
	}
	Set-Content -LiteralPath $stamp -Value (Get-Date).ToUniversalTime().ToString('o')
}
$code = Invoke-Godot $arguments
if ($code -ne 0) {
	Write-Host "The preview stopped with exit code $code; run it from a terminal with godot --path game res://view/skin_preview.tscn -- --skin=$Pack to see why" -ForegroundColor Red
}
exit $code
