<#
Installs Vein for the current user. No administrator rights needed.

  Install.cmd                       Start menu, "vein" in Win+R and "Open in Vein" on folders
  Install.cmd -NoExplorer           same, without the right-click entry
  Install.cmd -Folder D:\Apps\Vein
  Install.cmd -Uninstall            removes everything but your session and settings
#>
param(
    [string]$Source,
    [string]$Folder = (Join-Path $env:LOCALAPPDATA 'Programs\Vein'),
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
$fontsFrom = Join-Path $PSScriptRoot '..\assets\fonts'
$fontsTo = Join-Path $env:LOCALAPPDATA 'Vein\fonts'
$hkcu = [Microsoft.Win32.Registry]::CurrentUser

function Set-Key([string]$key, [hashtable]$values) {
    $k = $hkcu.CreateSubKey($key)
    foreach ($n in $values.Keys) { $k.SetValue($n, $values[$n]) }
    $k.Close()
}

if ($Uninstall) {
    $k = $hkcu.OpenSubKey($appPath)
    $exe = if ($k) { $k.GetValue(''); $k.Close() } else { Join-Path $Folder 'vein.exe' }
    if (Test-Path -LiteralPath $exe) { Remove-Item -LiteralPath $exe }
    $dir = Split-Path $exe
    if ((Test-Path -LiteralPath $dir) -and -not (Get-ChildItem -LiteralPath $dir -Force)) { Remove-Item -LiteralPath $dir }
    if (Test-Path -LiteralPath $shortcut) { Remove-Item -LiteralPath $shortcut }
    if (Test-Path -LiteralPath $fontsTo) { Remove-Item -LiteralPath $fontsTo -Recurse }
    foreach ($m in @($appPath) + $menus.Keys) { $hkcu.DeleteSubKeyTree($m, $false) }
    "Vein was removed. Your session and settings are still in $(Join-Path $env:LOCALAPPDATA 'Vein')."
    return
}

if (-not (Test-Path -LiteralPath $Source)) { throw "$Source is missing. Build it first: blood build vein.main -o build/vein.exe" }
$exe = Join-Path $Folder 'vein.exe'
[void](New-Item -ItemType Directory -Force $Folder)
# A running program cannot be replaced, but it can be renamed.
Get-ChildItem -LiteralPath $Folder -Filter 'vein.exe.*.old' | Remove-Item -ErrorAction SilentlyContinue
if (Test-Path -LiteralPath $exe) {
    try { Remove-Item -LiteralPath $exe }
    catch { Rename-Item -LiteralPath $exe "vein.exe.$PID.old" }
}
Copy-Item -LiteralPath $Source $exe
[void](New-Item -ItemType Directory -Force $fontsTo)
# Fonts are in use while Vein is open, and the same file does not need another copy.
foreach ($f in Get-ChildItem -LiteralPath $fontsFrom -File) {
    $d = Join-Path $fontsTo $f.Name
    if (-not (Test-Path -LiteralPath $d) -or (Get-Item -LiteralPath $d).Length -ne $f.Length) { Copy-Item -LiteralPath $f.FullName $d }
}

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
