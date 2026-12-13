<#
Leonida Patrol installer.

Finds a VISE install (any game runner, any folder: the folder that holds
vise_core.dll and vise.ini), copies the mod's scripts into its scripts
folder and sets the vise.ini values the mod needs. Your saved mod data
(scripts\.data\leonida_patrol.json) is never touched.

  LeonidaPatrolInstaller.exe                       find VISE, ask which one, install
  LeonidaPatrolInstaller.exe -Target "D:\Game"     install into that folder
  LeonidaPatrolInstaller.exe -Uninstall            remove the mod (keeps your saved data)
  LeonidaPatrolInstaller.exe -Yes                  no questions (first install found)
#>
param(
    [string]$Target = "",
    [switch]$Uninstall,
    [switch]$Yes
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$Source = Join-Path $RepoRoot "scripts"
$ModFiles = @("leonida_patrol.luau")
$ModDirs = @("leonida_patrol")
$LibPattern = "leonida_patrol_*.luau" # the mod's require() modules in scripts\lib
$IniValues = [ordered]@{ "enable_overlay" = "true"; "max_source_bytes" = "262144" }

function Say([string]$text, [string]$color = "Gray") { Write-Host $text -ForegroundColor $color }

function Test-ViseFolder([string]$dir) {
    return (Test-Path -LiteralPath (Join-Path $dir "vise_core.dll")) -or
           (Test-Path -LiteralPath (Join-Path $dir "vise.ini"))
}

# Folders that look like a VISE install, from quick places first, then a
# shallow search of every fixed drive.
function Find-ViseFolders {
    $found = New-Object System.Collections.Generic.List[string]
    $add = {
        param($d)
        try { $full = (Resolve-Path -LiteralPath $d).Path } catch { return }
        if (-not $found.Contains($full)) { $found.Add($full) }
    }
    $drives = Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Root -match '^[A-Z]:\\$' -and $_.Used -gt 0 }
    Say "Looking for VISE (vise_core.dll) on $(($drives | ForEach-Object { $_.Root.TrimEnd('\') }) -join ', '), this takes up to a minute ..."
    foreach ($drv in $drives) {
        try {
            Get-ChildItem -LiteralPath $drv.Root -Filter "vise_core.dll" -File -Recurse -Depth 4 -ErrorAction SilentlyContinue |
                Where-Object { $_.FullName -notmatch '\\(Windows|\$Recycle\.Bin|ProgramData\\Microsoft)\\' } |
                ForEach-Object { & $add $_.DirectoryName }
        } catch { }
    }
    # not the VISE download itself (it has the VISE installer) or a backup copy;
    # installs that already ran (vise.log) first
    $real = @($found | Where-Object {
        -not (Test-Path -LiteralPath (Join-Path $_ "Install-VISE.cmd")) -and $_ -notmatch 'backup'
    } | Sort-Object { -not (Test-Path -LiteralPath (Join-Path $_ "vise.log")) })
    return ,$real
}

function Pick-Folder {
    try {
        Add-Type -AssemblyName System.Windows.Forms
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = "Pick the folder that holds vise_core.dll and vise.ini"
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { return $dlg.SelectedPath }
    } catch { }
    return (Read-Host "Path of the VISE folder (holds vise_core.dll)")
}

# Sets key = value in the [vise] section of vise.ini (adds what is missing).
function Set-ViseIni([string]$ini, $values) {
    $lines = @()
    if (Test-Path -LiteralPath $ini) {
        $lines = @(Get-Content -LiteralPath $ini)
        $backup = "$ini.leonida-backup"
        if (-not (Test-Path -LiteralPath $backup)) { Copy-Item -LiteralPath $ini $backup }
    }
    if (-not ($lines | Where-Object { $_ -match '^\s*\[vise\]\s*$' })) { $lines = @("[vise]") + $lines }
    $changed = @()
    foreach ($key in $values.Keys) {
        $want = $values[$key]
        $i = -1
        for ($n = 0; $n -lt $lines.Count; $n++) {
            if ($lines[$n] -match "^\s*$([regex]::Escape($key))\s*=") { $i = $n; break }
        }
        if ($i -ge 0) {
            $have = ($lines[$i] -split "=", 2)[1].Trim()
            $keep = $false
            if ($key -eq "max_source_bytes") { $num = 0; if ([int]::TryParse($have, [ref]$num) -and $num -ge [int]$want) { $keep = $true } }
            elseif ($have -eq $want) { $keep = $true }
            if (-not $keep) { $lines[$i] = "$key = $want"; $changed += "$key = $want" }
        } else {
            # right after the [vise] header
            $h = 0
            for ($n = 0; $n -lt $lines.Count; $n++) { if ($lines[$n] -match '^\s*\[vise\]\s*$') { $h = $n; break } }
            $before = @($lines[0..$h])
            $after = if ($h + 1 -lt $lines.Count) { @($lines[($h + 1)..($lines.Count - 1)]) } else { @() }
            $lines = $before + @("$key = $want") + $after
            $changed += "$key = $want"
        }
    }
    if ($changed.Count -gt 0) {
        Set-Content -LiteralPath $ini -Value $lines -Encoding ascii
        Say ("vise.ini: " + ($changed -join ", ")) "Cyan"
    } else {
        Say "vise.ini: already set" "DarkGray"
    }
}

# --- where to install ---------------------------------------------------------
Say ""
Say "  LEONIDA PATROL  -  police mod for GTA VI (VISE)" "White"
Say ""
if (-not (Test-Path -LiteralPath (Join-Path $Source "leonida_patrol.luau"))) {
    Say "The mod files are missing next to the installer ($Source)." "Red"
    exit 1
}

if ($Target -eq "") {
    $list = Find-ViseFolders
    if ($list.Count -eq 0) {
        Say "No VISE install found. Pick its folder by hand." "Yellow"
        $Target = Pick-Folder
    } elseif ($list.Count -eq 1 -or $Yes) {
        $Target = $list[0]
        Say "Found VISE in $Target"
    } else {
        Say "Found more than one VISE install:"
        for ($n = 0; $n -lt $list.Count; $n++) { Say ("  [{0}] {1}" -f ($n + 1), $list[$n]) "White" }
        Say "  [0] another folder"
        $pick = Read-Host "Which one"
        $num = 0
        if ([int]::TryParse($pick, [ref]$num) -and $num -ge 1 -and $num -le $list.Count) { $Target = $list[$num - 1] }
        else { $Target = Pick-Folder }
    }
}
if ([string]::IsNullOrWhiteSpace($Target) -or -not (Test-Path -LiteralPath $Target)) {
    Say "No folder picked. Nothing was changed." "Yellow"
    exit 1
}
$Target = (Resolve-Path -LiteralPath $Target).Path
if (-not (Test-ViseFolder $Target)) {
    Say "$Target has no vise_core.dll or vise.ini. Install VISE there first (Install-VISE.cmd from the VISE Runner Bundle)." "Red"
    exit 1
}
$Scripts = Join-Path $Target "scripts"
$PluginFile = Join-Path $Target "plugins\leonida_native.asi"

# The running game locks a loaded plugin: it can be moved, but not overwritten.
function Move-OldPlugin {
    if (Test-Path -LiteralPath $PluginFile) {
        $old = Join-Path $Target "plugins\.disabled"
        New-Item -ItemType Directory -Force -Path $old | Out-Null
        Move-Item -LiteralPath $PluginFile -Destination (Join-Path $old ("leonida_native." + (Get-Date).Ticks + ".asi.bak"))
    }
}

# --- uninstall ------------------------------------------------------------------
if ($Uninstall) {
    foreach ($f in $ModFiles) { $p = Join-Path $Scripts $f; if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } }
    foreach ($d in $ModDirs) { $p = Join-Path $Scripts $d; if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force } }
    Get-ChildItem -Path (Join-Path $Scripts "lib") -Filter $LibPattern -File -ErrorAction SilentlyContinue | Remove-Item -Force
    Move-OldPlugin
    Say "Leonida Patrol removed from $Scripts (your saved data in scripts\.data is kept)." "Green"
    exit 0
}

# --- install --------------------------------------------------------------------
if (-not $Yes) {
    $ok = Read-Host "Install Leonida Patrol into $Scripts ? [Y/n]"
    if ($ok -match '^[nN]') { Say "Nothing was changed."; exit 0 }
}
New-Item -ItemType Directory -Force -Path $Scripts | Out-Null
if (-not (Test-Path -LiteralPath (Join-Path $Scripts "lib\ui_kit.luau"))) {
    Say "Warning: scripts\lib\ui_kit.luau is missing. The mod needs VISE 0.4.0 or newer; with an older VISE the HUD falls back to plain boxes." "Yellow"
}
foreach ($f in $ModFiles) { Copy-Item -LiteralPath (Join-Path $Source $f) -Destination $Scripts -Force }
foreach ($d in $ModDirs) {
    $dest = Join-Path $Scripts $d
    New-Item -ItemType Directory -Force -Path $dest | Out-Null
    Copy-Item -Path (Join-Path (Join-Path $Source $d) "*") -Destination $dest -Recurse -Force
}
$newPlugin = Join-Path $RepoRoot "plugins\leonida_native.asi"
if (-not (Test-Path -LiteralPath $PluginFile) -or (Get-FileHash -LiteralPath $PluginFile).Hash -ne (Get-FileHash -LiteralPath $newPlugin).Hash) {
    Move-OldPlugin
    New-Item -ItemType Directory -Force -Path (Split-Path $PluginFile) | Out-Null
    Copy-Item -LiteralPath $newPlugin -Destination $PluginFile
    Say "Plugin leonida_native installed. Restart the game if it is running."
}
$libDest = Join-Path $Scripts "lib"
New-Item -ItemType Directory -Force -Path $libDest | Out-Null
$libFiles = @(Get-ChildItem -Path (Join-Path $Source "lib") -Filter $LibPattern -File)
foreach ($l in $libFiles) { Copy-Item -LiteralPath $l.FullName -Destination $libDest -Force }
Set-ViseIni (Join-Path $Target "vise.ini") $IniValues
$count = (Get-ChildItem -LiteralPath (Join-Path $Scripts "leonida_patrol") -Recurse -File).Count + $ModFiles.Count + $libFiles.Count
Say ""
Say "Installed: $count files in $Scripts" "Green"
Say "Start the game (or keep it running: the script reloads itself) and look for 'leonida_patrol: loaded' in $Target\vise.log."
exit 0
