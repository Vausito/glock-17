# Glock 17 installer.
# Finds LMB / VODKA / other VISE installs, then copies (or removes) the mod's files.
# It only touches these files:
#   plugins\glock17_store.asi
#   scripts\glock17.luau, scripts\glock17_preview.luau, scripts\lib\glock17_parts.luau
#   mods\stream\addon\gl_*.zdr and gl_*.ztyp   (117 models, 234 files)
#   mods\textures\glock17\*.dgtex              (55 textures)
# It never starts the game, never downloads anything and never changes other files.
param(
    [string]$Target,          # install folder (skips the menu)
    [switch]$Uninstall,
    [string[]]$SearchRoot,    # extra folders to search (also used by tests)
    [switch]$NoDefaultSearch  # search only -SearchRoot (tests)
)
$ErrorActionPreference = 'Stop'
$PackageDir = Split-Path -Parent $PSScriptRoot
$Files = @(
    'plugins\glock17_store.asi',
    'scripts\glock17.luau',
    'scripts\glock17_preview.luau',
    'scripts\lib\glock17_parts.luau')
$AddonCount = 234   # gl_*.zdr and gl_*.ztyp
$TextureCount = 55  # mods\textures\glock17\*.dgtex

function Say([string]$t, [string]$c = 'Gray') { Write-Host $t -ForegroundColor $c }

function Get-AddonFiles([string]$Base) {
    @(Get-ChildItem -LiteralPath (Join-Path $Base 'mods\stream\addon') -Filter 'gl_*' -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Extension -eq '.zdr' -or $_.Extension -eq '.ztyp' })
}
function Get-TextureFiles([string]$Base) {
    @(Get-ChildItem -LiteralPath (Join-Path $Base 'mods\textures\glock17') -Filter '*.dgtex' -File -ErrorAction SilentlyContinue)
}

# ------------------------------------------------------------------ detection
# A VISE install folder is the folder of the game runner exe (VISE loads from there):
#   LMB:   <LMB>\bin\larp*.exe          (not larp-launcher.exe, which is the desktop launcher)
#   VODKA: <VODKA>\vodka.exe
#   other: larp*.exe / victory*.exe ... next to vise_core.dll
function Get-RunnerKind([string]$Dir) {
    if (-not [IO.Directory]::Exists($Dir)) { return $null }
    $exes = @(Get-ChildItem -LiteralPath $Dir -Filter '*.exe' -File -ErrorAction SilentlyContinue | ForEach-Object { $_.Name.ToLower() })
    # VODKA: the runner is vodka.exe (setup / launcher / downloaded installers are not)
    if ($exes -contains 'vodka.exe') { return 'VODKA' }
    if ($exes | Where-Object { $_ -like 'larp*.exe' -and $_ -notlike 'larp-launcher*' }) {
        $parent = Split-Path -Parent $Dir
        if ((Split-Path -Leaf $Dir) -ieq 'bin' -and $parent -and [IO.File]::Exists((Join-Path $parent 'larp-launcher.exe'))) { return 'LMB' }
        return 'larp'
    }
    if ([IO.File]::Exists((Join-Path $Dir 'vise_core.dll')) -and ($exes | Where-Object { $_ -like 'victory*.exe' -or $_ -like 'minixs*.exe' })) { return 'runner' }
    return $null
}

$script:Found = [ordered]@{}
function Add-Candidate([string]$Dir) {
    if ([string]::IsNullOrWhiteSpace($Dir)) { return }
    try { $Dir = [IO.Path]::GetFullPath($Dir).TrimEnd('\') } catch { return }
    if ($script:Found.Contains($Dir.ToLower())) { return }
    $kind = Get-RunnerKind $Dir
    if ($kind) { $script:Found[$Dir.ToLower()] = [pscustomobject]@{ Dir = $Dir; Kind = $kind } }
}
function Inspect([string]$Dir) {  # the folder itself and its bin\
    if ([string]::IsNullOrWhiteSpace($Dir) -or -not [IO.Directory]::Exists($Dir)) { return }
    Add-Candidate $Dir
    Add-Candidate (Join-Path $Dir 'bin')
}
function Find-Installs {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    foreach ($r in $SearchRoot) { Inspect $r; Get-ChildItem -LiteralPath $r -Directory -ErrorAction SilentlyContinue | ForEach-Object { Inspect $_.FullName } }
    if ($NoDefaultSearch) { return }
    # VODKA launcher settings
    try {
        $cfg = [IO.File]::ReadAllText((Join-Path $env:APPDATA 'app.skuza.vodka\launcher-config.json')) | ConvertFrom-Json
        if ($cfg.paths.larpExe) { Inspect (Split-Path -Parent $cfg.paths.larpExe) }
    } catch {}
    # running runner processes
    Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like 'larp*' -or $_.ProcessName -like 'vodka*' } |
        ForEach-Object { try { Inspect (Split-Path -Parent $_.Path) } catch {} }
    # around this package, and common user folders (one level deep)
    $roots = @((Split-Path -Parent $PackageDir), [Environment]::GetFolderPath('Desktop'),
               (Join-Path $env:USERPROFILE 'Downloads'), [Environment]::GetFolderPath('MyDocuments'))
    foreach ($root in $roots) {
        if ($sw.ElapsedMilliseconds -gt 4000) { break }
        Inspect $root
        Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue | Select-Object -First 80 | ForEach-Object { Inspect $_.FullName }
    }
    # fixed drives: top folders, and one level below folders that look like games / mods
    foreach ($drv in [IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady }) {
        foreach ($td in Get-ChildItem -LiteralPath $drv.RootDirectory.FullName -Directory -ErrorAction SilentlyContinue) {
            if ($sw.ElapsedMilliseconds -gt 8000) { break }
            Inspect $td.FullName
            if ($td.Name -match '(?i)gta|game|lmb|larp|vodka|vise|mod|desktop') {
                Get-ChildItem -LiteralPath $td.FullName -Directory -ErrorAction SilentlyContinue | Select-Object -First 80 | ForEach-Object { Inspect $_.FullName }
            }
        }
    }
}

function Get-ViseState([string]$Dir) {
    if (-not [IO.File]::Exists((Join-Path $Dir 'vise_core.dll'))) { return 'no VISE' }
    if (-not [IO.File]::Exists((Join-Path $Dir 'ViceHook.dll'))) { return 'VISE without its ViceHook.dll' }
    if (-not [IO.File]::Exists((Join-Path $Dir 'plugins\vise-luau.asi'))) { return 'VISE without plugins\vise-luau.asi (its Luau runtime)' }
    if (-not [IO.File]::Exists((Join-Path $Dir 'scripts\lib\menu_bridge.luau'))) { return 'VISE without vise-menu (scripts\lib\menu_bridge.luau)' }
    if (-not [IO.File]::Exists((Join-Path $Dir 'plugins\vise-textures.asi'))) {
        if ([IO.File]::Exists((Join-Path $Dir 'plugins\.disabled\vise-textures.asi'))) { return 'its texture plugin is disabled (move plugins\.disabled\vise-textures.asi into plugins\)' }
        return 'VISE without its texture plugin (plugins\vise-textures.asi)'
    }
    return 'VISE ready'
}
function Test-Installed([string]$Dir) { [IO.File]::Exists((Join-Path $Dir 'scripts\glock17.luau')) }

function Test-GameRunning([string]$Dir) {
    foreach ($p in Get-Process -ErrorAction SilentlyContinue) {
        try { if ($p.Path -and (Split-Path -Parent $p.Path) -ieq $Dir) { return $true } } catch {}
    }
    return $false
}

# ------------------------------------------------------------------ actions
function Install-To([string]$Dir) {
    foreach ($f in $Files) {
        if (-not [IO.File]::Exists((Join-Path $PackageDir $f))) { throw "Missing file in the package: $f. Extract the whole zip first." }
    }
    $addon = Get-AddonFiles $PackageDir
    $tex = Get-TextureFiles $PackageDir
    if ($addon.Count -ne $AddonCount) { throw "Missing model files in the package ($($addon.Count) of $AddonCount). Extract the whole zip first." }
    if ($tex.Count -ne $TextureCount) { throw "Missing texture files in the package ($($tex.Count) of $TextureCount). Extract the whole zip first." }
    foreach ($d in 'plugins', 'scripts\lib', 'mods\stream\addon', 'mods\textures\glock17') { New-Item -ItemType Directory -Force -Path (Join-Path $Dir $d) | Out-Null }
    foreach ($f in $Files) {
        Copy-Item -LiteralPath (Join-Path $PackageDir $f) -Destination (Join-Path $Dir $f) -Force
        Say "  copied $f"
    }
    foreach ($f in $addon) { Copy-Item -LiteralPath $f.FullName -Destination (Join-Path $Dir 'mods\stream\addon') -Force }
    Say "  copied $($addon.Count) model files (117 models) into mods\stream\addon"
    foreach ($f in $tex) { Copy-Item -LiteralPath $f.FullName -Destination (Join-Path $Dir 'mods\textures\glock17') -Force }
    Say "  copied $($tex.Count) textures into mods\textures\glock17"
}
function Uninstall-From([string]$Dir) {
    foreach ($f in $Files) {
        $p = Join-Path $Dir $f
        if ([IO.File]::Exists($p)) { Remove-Item -LiteralPath $p -Force; Say "  removed $f" }
    }
    $n = 0
    foreach ($f in Get-AddonFiles $Dir) { Remove-Item -LiteralPath $f.FullName -Force; $n++ }
    if ($n) { Say "  removed $n model files (gl_*.zdr, gl_*.ztyp) from mods\stream\addon" }
    $t = Join-Path $Dir 'mods\textures\glock17'
    if ([IO.Directory]::Exists($t)) { Remove-Item -LiteralPath $t -Recurse -Force; Say '  removed mods\textures\glock17' }
}

function Run([string]$Dir, [bool]$Remove) {
    if (Test-GameRunning $Dir) { Say 'The game is running from this folder. Close it first, then run the installer again.' 'Red'; return $false }
    if ($Remove) { Uninstall-From $Dir; Say 'Glock 17 removed.' 'Green'; return $true }
    $vise = Get-ViseState $Dir
    if ($vise -ne 'VISE ready') {
        Say "Cannot install here: $vise." 'Red'
        Say 'Install VISE 1.2.1 (its whole package, with plugins\ and scripts\lib\) into this folder first, then run this installer again.' 'Yellow'
        return $false
    }
    Install-To $Dir
    Say 'Glock 17 installed. Start the game: the Klose K17 is now a Glock 17.' 'Green'
    return $true
}

# ------------------------------------------------------------------ main
Say ''
Say 'Glock 17 installer (GTA VI v1.0.2.1, needs VISE)' 'Cyan'
Say '--------------------------------------------------' 'Cyan'

if ($Target) {
    $ok = Run ([IO.Path]::GetFullPath($Target).TrimEnd('\')) $Uninstall.IsPresent
    if (-not $ok) { exit 1 } else { exit 0 }
}

Say 'Looking for LMB / VODKA installs...'
Find-Installs
$list = @($script:Found.Values)
for (;;) {
    Say ''
    if ($list.Count -eq 0) { Say 'No install found automatically.' 'Yellow' }
    for ($i = 0; $i -lt $list.Count; $i++) {
        $c = $list[$i]; $state = Get-ViseState $c.Dir
        $inst = if (Test-Installed $c.Dir) { ', Glock 17 installed' } else { '' }
        $color = if ($state -eq 'VISE ready') { 'White' } else { 'DarkGray' }
        Say ("  [{0}] {1,-6} {2}  ({3}{4})" -f ($i + 1), $c.Kind, $c.Dir, $state, $inst) $color
    }
    Say '  [B] Browse for the folder myself (the folder with vodka.exe, or LMB''s bin folder)'
    Say '  [Q] Quit'
    $a = (Read-Host 'Choose').Trim()
    if ($a -match '^[Qq]$') { exit 0 }
    $dir = $null
    if ($a -match '^[Bb]$') {
        Add-Type -AssemblyName System.Windows.Forms
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = 'Select the folder that contains vise_core.dll (VODKA: the vodka.exe folder; LMB: the bin folder)'
        if ($dlg.ShowDialog() -eq 'OK') { $dir = $dlg.SelectedPath }
    } elseif ($a -match '^\d+$' -and [int]$a -ge 1 -and [int]$a -le $list.Count) {
        $dir = $list[[int]$a - 1].Dir
    }
    if (-not $dir) { continue }
    if ((Split-Path -Leaf $dir) -ine 'bin' -and [IO.File]::Exists((Join-Path $dir 'bin\vise_core.dll'))) { $dir = Join-Path $dir 'bin' }
    $remove = $false
    if (Test-Installed $dir) {
        $b = (Read-Host "Glock 17 is already in $dir. [U]pdate, [R]emove or [C]ancel?").Trim()
        if ($b -match '^[Rr]$') { $remove = $true } elseif ($b -notmatch '^[Uu]$') { continue }
    }
    Say ''
    [void](Run $dir $remove)
    Say ''
    [void](Read-Host 'Press Enter to close')
    exit 0
}
