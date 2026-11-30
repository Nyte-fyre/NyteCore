# Builds two throwaway consumer addons that each EMBED their own copy of this
# NyteCore, to test the version election in game:
#   NyteCoreTestA  embeds this build
#   NyteCoreTestB  embeds this build + 1 (so B's copy must win)
#
#   powershell -ExecutionPolicy Bypass -File tools\make-test-addons.ps1
#   powershell -ExecutionPolicy Bypass -File tools\make-test-addons.ps1 -Remove
#
# Set WOW_ADDONS_DIR (or -AddOnsDir) to override the default AddOns path.
# Only folders this script made (marker file) are ever replaced or removed.
param(
    [string]$AddOnsDir = $env:WOW_ADDONS_DIR,
    [switch]$Remove
)
$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
if (-not $AddOnsDir) { $AddOnsDir = "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns" }
if (-not (Test-Path $AddOnsDir)) { throw "AddOns folder not found: $AddOnsDir (set WOW_ADDONS_DIR)" }

$marker = ".nytecore-test-addon"
$versionText = Get-Content (Join-Path $repo "Version.lua") -Raw
if ($versionText -notmatch "local NYTECORE_BUILD = (\d+)") { throw "NYTECORE_BUILD not found in Version.lua" }
$build = [int]$Matches[1]
$tests = @(@{ Name = "NyteCoreTestA"; Build = $build }, @{ Name = "NyteCoreTestB"; Build = $build + 1 })

foreach ($t in $tests) {
    $dir = Join-Path $AddOnsDir $t.Name
    if (Test-Path $dir) {
        if (-not (Test-Path (Join-Path $dir $marker))) { throw "$dir exists and wasn't made by this script; leaving it alone." }
        Remove-Item -Recurse -Force $dir
        Write-Host "Removed $dir"
    }
    if ($Remove) { continue }

    $lib = Join-Path $dir "Libs\NyteCore"
    New-Item -ItemType Directory -Force $lib | Out-Null
    New-Item -ItemType File (Join-Path $dir $marker) | Out-Null
    Copy-Item (Join-Path $repo "embed.xml") $lib
    Copy-Item (Join-Path $repo "*.lua") $lib
    Copy-Item -Recurse (Join-Path $repo "Libs") (Join-Path $lib "Libs")
    $v = Join-Path $lib "Version.lua"
    $text = [IO.File]::ReadAllText($v) -replace "local NYTECORE_BUILD = \d+", ("local NYTECORE_BUILD = " + $t.Build)
    [IO.File]::WriteAllText($v, $text)
    Copy-Item (Join-Path $PSScriptRoot "testaddon\Main.lua") $dir
    $toc = @(
        "## Interface: 16001",
        ("## Title: " + $t.Name + " (NyteCore embed test)"),
        "## Notes: Throwaway test addon. Delete with tools\make-test-addons.ps1 -Remove.",
        ("## SavedVariables: " + $t.Name + "DB"),
        ("## SavedVariablesPerCharacter: " + $t.Name + "CharDB"),
        "",
        "Libs\NyteCore\embed.xml",
        "Main.lua"
    )
    [IO.File]::WriteAllLines((Join-Path $dir ($t.Name + ".toc")), $toc)
    Write-Host ("Made " + $dir + " (embeds NyteCore build " + $t.Build + ")")
}
