<#
  make_release.ps1 - builds the player-ready Windows zip for DW1Godot.

  Run from the project folder, with Godot CLOSED:
    powershell -ExecutionPolicy Bypass -File .\make_release.ps1 -Godot "C:\path\to\Godot_v4.7.2-stable_win64.exe"

  (If you leave -Godot out it uses the GODOT environment variable.)
  Needs: the Windows export templates installed (Godot: Editor > Manage Export Templates),
  and addons\tinsel_mt32\bin\libtinsel_mt32.windows.template_release.x86_64.dll built.
  Nothing in your project is changed or deleted; everything goes into build\.
#>
param(
  [string]$Godot = $env:GODOT,
  [switch]$SkipExport
)
$ErrorActionPreference = "Stop"
Set-Location -LiteralPath $PSScriptRoot

if (-not $SkipExport -and (-not $Godot -or -not (Test-Path -LiteralPath $Godot))) {
  throw "Godot not found. Pass -Godot ""C:\path\to\Godot.exe"" (the normal, non-console .exe is fine) or set the GODOT environment variable."
}

# Version comes from the code, so the zip name can never disagree with the game.
$bi = Get-Content -LiteralPath "engine\core\build_info.gd" -Raw
if ($bi -notmatch 'const VERSION\s*:=\s*"([^"]+)"') { throw "Could not read VERSION from engine\core\build_info.gd" }
$ver = $Matches[1]
$name = "DW1Godot"
$out = Join-Path $PSScriptRoot "build"
$stage = Join-Path $out $name
$zip = Join-Path $out "$name-v$ver-windows-x64.zip"
Write-Host "Building $name v$ver"

$dll = "addons\tinsel_mt32\bin\libtinsel_mt32.windows.template_release.x86_64.dll"
if (-not (Test-Path -LiteralPath $dll)) { throw "Missing $dll (the MT-32 extension must be built first)." }

# Start from a clean staging folder (only inside build\).
if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
New-Item -ItemType Directory -Path $stage | Out-Null

if (-not $SkipExport) {
  Write-Host "Importing resources..."
  # Godot's normal .exe is a "windows app", so a plain & call returns immediately.
  # Start-Process -Wait really waits until it has finished writing the exe.
  $p = Start-Process -FilePath $Godot -Wait -PassThru -ArgumentList @("--headless", "--path", "`"$PSScriptRoot`"", "--import")
  Write-Host "Exporting (this can take a minute)..."
  $target = Join-Path $stage "$name.exe"
  $p = Start-Process -FilePath $Godot -Wait -PassThru -ArgumentList @("--headless", "--path", "`"$PSScriptRoot`"", "--export-release", "`"Windows Desktop`"", "`"$target`"")
  if ($p.ExitCode -ne 0) { throw "Godot export failed (exit code $($p.ExitCode)). Are the export templates installed?" }
}
$exe = Join-Path $stage "$name.exe"
if (-not (Test-Path -LiteralPath $exe)) { throw "Export did not produce $exe" }

# The MT-32 extension must sit next to the exe. Godot normally copies it; make sure.
$dllName = Split-Path $dll -Leaf
if (-not (Test-Path -LiteralPath (Join-Path $stage $dllName))) {
  Write-Host "Godot did not copy the MT-32 DLL; copying it next to the exe."
  Copy-Item -LiteralPath $dll -Destination $stage
}

# data\ - empty, with a note.
$data = Join-Path $stage "data"
New-Item -ItemType Directory -Path $data -Force | Out-Null
Set-Content -LiteralPath (Join-Path $data "PUT YOUR DISCWLD FOLDER HERE.txt") -Encoding ASCII -Value @(
  "Put your own copy of the Discworld 1 files in this folder.",
  "You need the DISCWLD folder (it contains INDEX and the .SCN files).",
  "See README.txt for details. No game files are included with DW1Godot.")

# Documents.
Copy-Item -LiteralPath "README.md" -Destination (Join-Path $stage "README.txt")
Copy-Item -LiteralPath "LICENSE" -Destination $stage
Copy-Item -LiteralPath "NOTICE" -Destination $stage
Copy-Item -LiteralPath "licenses" -Destination $stage -Recurse
# RecompLauncher reads this from the top of the package, next to the program.
Copy-Item -LiteralPath "recomplauncher.json" -Destination $stage

# Safety check: no game data, ROMs or soundfonts may ever be in the release.
$bad = Get-ChildItem -LiteralPath $stage -Recurse -File | Where-Object {
  $_.Name -match '\.(scn|gra|rom|sf2|smf|sfx)$' -or $_.Name -in @("INDEX","DISCWLD.CD") -or $_.FullName -match '\\DISCWLD\\' }
if ($bad) { $bad | ForEach-Object { Write-Host "NOT ALLOWED: $($_.FullName)" }; throw "Release contains game data - stopping." }

# Zip (done by hand so the paths use / and open correctly everywhere).
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
$fs = [System.IO.File]::Open($zip, [System.IO.FileMode]::Create)
$za = New-Object System.IO.Compression.ZipArchive($fs, [System.IO.Compression.ZipArchiveMode]::Create)
$root = (Resolve-Path -LiteralPath $out).Path.TrimEnd('\') + '\'
foreach ($f in Get-ChildItem -LiteralPath $stage -Recurse -File) {
  $rel = $f.FullName.Substring($root.Length).Replace('\','/')
  [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($za, $f.FullName, $rel, [System.IO.Compression.CompressionLevel]::Optimal)
}
$za.Dispose(); $fs.Dispose()

Write-Host ""
Write-Host "Done: $zip"
Write-Host ("Size: {0:N1} MB" -f ((Get-Item -LiteralPath $zip).Length / 1MB))
Write-Host "Files in zip:"
Get-ChildItem -LiteralPath $stage -Recurse -File | ForEach-Object { "  " + $_.FullName.Substring($root.Length) }
