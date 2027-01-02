<#
Installs Vein for the current user. No administrator rights needed.

  Install.cmd                       Start menu, "vein" in Win+R and "Open in Vein" on folders
  Install.cmd -NoExplorer           same, without the right-click entry
  Install.cmd -Folder D:\Apps\Vein
  Install.cmd -DefaultTerminal     also receive external consoles on Windows 11
  Install.cmd -RestoreTerminal     restore your previous default and keep Vein
  Install.cmd -Uninstall            removes everything but your session and settings
#>
param(
    [string]$Source,
    [string]$Folder = (Join-Path $env:LOCALAPPDATA 'Programs\Vein'),
    [switch]$Update,
    [switch]$DefaultTerminal,
    [switch]$RestoreTerminal,
    [switch]$NoExplorer,
    [switch]$Uninstall
)
$ErrorActionPreference = 'Stop'

# The release zip has the program at its root; a checkout has it in build.
if (-not $Source) {
    $Source = Join-Path $PSScriptRoot '..\vein.exe'
    if (-not (Test-Path -LiteralPath $Source)) { $Source = Join-Path $PSScriptRoot '..\build\vein.exe' }
}

$shortcut = Join-Path ([Environment]::GetFolderPath('Programs')) 'Vein.lnk'
$appPath = 'Software\Microsoft\Windows\CurrentVersion\App Paths\vein.exe'
$menus = @{ 'Software\Classes\Directory\shell\Vein' = '%1'; 'Software\Classes\Directory\Background\shell\Vein' = '%V' }
# Microsoft's console host. Without it Vein uses the slower one in Windows.
$hostFiles = 'conpty.dll', 'OpenConsole.exe', 'OpenConsoleProxy.dll'
$registration = Join-Path $PSScriptRoot 'default-terminal.ps1'
if ($RestoreTerminal -or $Uninstall) {
    & $registration -Restore
    if (!$Uninstall) { return }
}
$fontsFrom = Join-Path $PSScriptRoot '..\assets\fonts'
$fontsTo = Join-Path $env:LOCALAPPDATA 'Vein\fonts'
$moduleTo = Join-Path $env:LOCALAPPDATA 'Vein\modules\PSReadLine'
$hkcu = [Microsoft.Win32.Registry]::CurrentUser

function Set-Key([string]$key, [hashtable]$values) {
    $k = $hkcu.CreateSubKey($key)
    foreach ($n in $values.Keys) { $k.SetValue($n, $values[$n]) }
    $k.Close()
}

if ($Uninstall) {
    $k = $hkcu.OpenSubKey($appPath)
    $exe = if ($k) { $k.GetValue(''); $k.Close() } else { Join-Path $Folder 'vein.exe' }
    $dir = Split-Path $exe
    foreach ($f in @('vein.exe', 'update.ps1') + $hostFiles) {
        $p = Join-Path $dir $f
        if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p }
    }
    if ((Test-Path -LiteralPath $dir) -and -not (Get-ChildItem -LiteralPath $dir -Force)) { Remove-Item -LiteralPath $dir }
    if (Test-Path -LiteralPath $shortcut) { Remove-Item -LiteralPath $shortcut }
    if (Test-Path -LiteralPath $fontsTo) { Remove-Item -LiteralPath $fontsTo -Recurse }
    if (Test-Path -LiteralPath $moduleTo) { Remove-Item -LiteralPath $moduleTo -Recurse }
    foreach ($m in @($appPath) + $menus.Keys) { $hkcu.DeleteSubKeyTree($m, $false) }
    "Vein was removed. Your session and settings are still in $(Join-Path $env:LOCALAPPDATA 'Vein')."
    return
}

if (-not (Test-Path -LiteralPath $Source)) { throw "$Source is missing. Build it first: blood build vein.main -o build/vein.exe" }
[void](New-Item -ItemType Directory -Force $Folder)
$Folder = (Resolve-Path -LiteralPath $Folder).Path
$exe = Join-Path $Folder 'vein.exe'
# A running program cannot be replaced, but it can be renamed.
function Copy-Program([string]$from, [string]$name) {
    $to = Join-Path $Folder $name
    Get-ChildItem -LiteralPath $Folder -Filter "$name.*.old" | Remove-Item -ErrorAction SilentlyContinue
    if ((Test-Path -LiteralPath $to) -and (Get-FileHash -LiteralPath $from).Hash -eq (Get-FileHash -LiteralPath $to).Hash) { return }
    $stage = "$to.$PID.new"
    $backup = "$to.$PID.old"
    Copy-Item -LiteralPath $from $stage
    try {
        if (Test-Path -LiteralPath $to) { [IO.File]::Move($to, $backup) }
        try { [IO.File]::Move($stage, $to) }
        catch {
            if (Test-Path -LiteralPath $backup) { [IO.File]::Move($backup, $to) }
            throw
        }
        if (Test-Path -LiteralPath $backup) { Remove-Item -LiteralPath $backup -ErrorAction SilentlyContinue }
    }
    finally { if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -ErrorAction SilentlyContinue } }
}
$moduleFrom = Join-Path $PSScriptRoot '..\assets\modules\PSReadLine'
if (-not (Test-Path -LiteralPath $moduleFrom)) {
    if ($Update) { throw 'Missing PowerShell module in release' }
    $moduleFrom = Join-Path $PSScriptRoot '..\build\modules\PSReadLine'
    & (Join-Path $PSScriptRoot 'psreadline.ps1') -To $moduleFrom
}
# New versions live alongside any module still loaded in an open pane.
foreach ($version in Get-ChildItem -LiteralPath $moduleFrom -Directory) {
    $target = Join-Path $moduleTo $version.Name
    if (Test-Path -LiteralPath "$target\PSReadLine.psd1") { continue }
    [void](New-Item -ItemType Directory -Force $moduleTo)
    Copy-Item -LiteralPath $version.FullName -Recurse "$target.$PID.new"
    Move-Item -LiteralPath "$target.$PID.new" $target
}
$hostFrom = Split-Path $Source
if (-not (Test-Path -LiteralPath (Join-Path $hostFrom 'conpty.dll'))) {
    if ($Update) { throw 'Missing console host in release' }
    $hostFrom = Join-Path $PSScriptRoot '..\build\conpty'
    if (-not (Test-Path -LiteralPath (Join-Path $hostFrom 'OpenConsoleProxy.dll'))) {
        try { [void](& (Join-Path $PSScriptRoot 'conpty.ps1') -To $hostFrom) }
        catch { Write-Warning "Could not download the console host, so Vein will use the slower one in Windows. $_" }
    }
}
Copy-Program (Join-Path $PSScriptRoot 'update.ps1') 'update.ps1'
foreach ($f in $hostFiles) {
    $p = Join-Path $hostFrom $f
    if (Test-Path -LiteralPath $p) { Copy-Program $p $f }
}
[void](New-Item -ItemType Directory -Force $fontsTo)
# Fonts are in use while Vein is open, and the same file does not need another copy.
# Copies set aside by an earlier update go once no window holds them.
Get-ChildItem -LiteralPath $fontsTo -Filter '*.old' | Remove-Item -Force -ErrorAction SilentlyContinue
foreach ($f in Get-ChildItem -LiteralPath $fontsFrom -File) {
    $d = Join-Path $fontsTo $f.Name
    if (-not (Test-Path -LiteralPath $d) -or (Get-Item -LiteralPath $d).Length -ne $f.Length) {
        try { Copy-Item -LiteralPath $f.FullName $d }
        catch {
            # An open font cannot be overwritten, but it can be moved out of the way.
            try {
                Rename-Item -LiteralPath $d "$($f.Name).$([guid]::NewGuid().ToString('N')).old"
                Copy-Item -LiteralPath $f.FullName $d
            }
            catch { Write-Warning "$($f.Name) is in use, so it was not updated." }
        }
    }
}

Copy-Program $Source 'vein.exe'
if ($Update) { return }
$l = (New-Object -ComObject WScript.Shell).CreateShortcut($shortcut)
$l.TargetPath = $exe
$l.WorkingDirectory = $env:USERPROFILE
$l.Description = 'Terminal'
$l.Save()
Set-Key $appPath @{ '' = $exe }
foreach ($m in $menus.Keys) {
    if ($NoExplorer) { $hkcu.DeleteSubKeyTree($m, $false) }
    else {
        Set-Key $m @{ '' = 'Open in Vein'; 'Icon' = $exe }
        Set-Key "$m\command" @{ '' = "`"$exe`" `"$($menus[$m])`"" }
    }
}
"Vein is installed in $exe"
if ($DefaultTerminal) { & $registration -Folder $Folder }
