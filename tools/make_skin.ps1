<#
.SYNOPSIS
Turns a folder of generated images into a skin pack the game accepts (#1727,
SKN-5, decision record 0014).

.DESCRIPTION
Name each image after the slot it fills, `<target>.<texture>.png` (for example
`cockpit.albedo.png`; the slots are in game\data\skins\slots.json). The script
resizes each image to its slot's size, refuses one that shows a seam where it
repeats, checks the pack's texture memory against the budget, and writes the
pack folder `<OutDir>\<Id>` with `skin.json` naming the source, generator and
licence of every texture. A refused pack writes nothing and lists each problem.
Send the pack to the headset with tools\push_skin.ps1. docs\skins.md has the
whole method.

The work is done by tools\make_skin.py (Python 3, standard library only, so
nothing else to install). Runs in Windows PowerShell 5.1. By hand:
  powershell -ExecutionPolicy Bypass -File tools\make_skin.ps1 my_images\rust rust `
    -Source "made on my PC from data\skin_prompts" -Generator "<model and runner>" -Licence "<model licence>"

.PARAMETER Images
The folder holding the slot images.

.PARAMETER Id
The pack's id, also its folder name: letters, digits, _ and - only.

.PARAMETER Name
The name shown in the dev menu. When left out, the name of the recipe with the
same id (tools\skin_recipes), or the id when there is no such recipe.

.PARAMETER Source
Where the images came from (written into each slot's "source").

.PARAMETER Generator
The image model and runner that made them, or "none" for hand-made files.

.PARAMETER Licence
The licence the images are under (for example the model's output terms or CC0-1.0).

.PARAMETER OutDir
Where the pack folder is written; the images folder's parent when left out.

.PARAMETER Slots
The slot list to check against; the game's own when left out (tests pass their own).
#>
[CmdletBinding()]
param(
	[Parameter(Mandatory = $true, Position = 0)]
	[string]$Images,
	[Parameter(Mandatory = $true, Position = 1)]
	[string]$Id,
	[string]$Name = '',
	[Parameter(Mandatory = $true)]
	[string]$Source,
	[Parameter(Mandatory = $true)]
	[string]$Generator,
	[Parameter(Mandatory = $true)]
	[string]$Licence,
	[string]$OutDir = '',
	[string]$Slots = ''
)

$ErrorActionPreference = 'Stop'

# The first Python 3 that answers: the Windows launcher, then python, then
# python3. Asking for the major version skips the Microsoft Store stub, which
# exists as `python` but only prints a hint.
function Find-Python {
	foreach ($candidate in @(@('py', '-3'), @('python'), @('python3'))) {
		if (-not (Get-Command $candidate[0] -CommandType Application -ErrorAction SilentlyContinue)) {
			continue
		}
		$launcher = $candidate[0]
		$extra = @($candidate | Select-Object -Skip 1)
		$previous = $ErrorActionPreference
		$ErrorActionPreference = 'Continue'
		try {
			$major = & $launcher @extra -c 'import sys; print(sys.version_info[0])' 2>$null
		} finally {
			$ErrorActionPreference = $previous
		}
		if ($LASTEXITCODE -eq 0 -and "$major".Trim() -eq '3') {
			return , (@($launcher) + $extra)
		}
	}
	return $null
}

$python = Find-Python
if (-not $python) {
	Write-Host 'Missing required tool: Python 3 (install it from python.org and tick "Add to PATH")' -ForegroundColor Red
	exit 1
}

$helper = Join-Path $PSScriptRoot 'make_skin.py'
$arguments = @($helper, $Images, $Id, '--source', $Source, '--generator', $Generator, '--licence', $Licence)
if ($Name) { $arguments += @('--name', $Name) }
if ($OutDir) { $arguments += @('--out', $OutDir) }
if ($Slots) { $arguments += @('--slots', $Slots) }

$launcher = $python[0]
$extra = @($python | Select-Object -Skip 1)
& $launcher @extra @arguments
exit $LASTEXITCODE
