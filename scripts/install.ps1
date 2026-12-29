<#
Instala Vein para el usuario actual, sin permisos de administrador.

  .\scripts\install.ps1                      menú Inicio y "vein" en Win+R
  .\scripts\install.ps1 -Explorador          suma "Abrir en Vein" al clic derecho en carpetas
  .\scripts\install.ps1 -Carpeta D:\Apps\Vein
  .\scripts\install.ps1 -Desinstalar         saca todo; la sesión guardada queda
#>
param(
    [string]$Origen = (Join-Path $PSScriptRoot '..\build\vein.exe'),
    [string]$Carpeta = (Join-Path $env:LOCALAPPDATA 'Programs\Vein'),
    [switch]$Explorador,
    [switch]$Desinstalar
)
$ErrorActionPreference = 'Stop'

$acceso = Join-Path ([Environment]::GetFolderPath('Programs')) 'Vein.lnk'
$ruta = 'Software\Microsoft\Windows\CurrentVersion\App Paths\vein.exe'
$menus = @{ 'Software\Classes\Directory\shell\Vein' = '%1'; 'Software\Classes\Directory\Background\shell\Vein' = '%V' }
$hkcu = [Microsoft.Win32.Registry]::CurrentUser

function Set-Clave([string]$clave, [hashtable]$valores) {
    $k = $hkcu.CreateSubKey($clave)
    foreach ($n in $valores.Keys) { $k.SetValue($n, $valores[$n]) }
    $k.Close()
}

if ($Desinstalar) {
    $k = $hkcu.OpenSubKey($ruta)
    $exe = if ($k) { $k.GetValue(''); $k.Close() } else { Join-Path $Carpeta 'vein.exe' }
    if (Test-Path -LiteralPath $exe) { Remove-Item -LiteralPath $exe }
    $dir = Split-Path $exe
    if ((Test-Path -LiteralPath $dir) -and -not (Get-ChildItem -LiteralPath $dir -Force)) { Remove-Item -LiteralPath $dir }
    if (Test-Path -LiteralPath $acceso) { Remove-Item -LiteralPath $acceso }
    foreach ($m in @($ruta) + $menus.Keys) { $hkcu.DeleteSubKeyTree($m, $false) }
    "Vein desinstalado. La sesión sigue en $(Join-Path $env:LOCALAPPDATA 'Vein')."
    return
}

if (-not (Test-Path -LiteralPath $Origen)) { throw "No está $Origen. Compilá antes: blood build vein.main -o build/vein.exe" }
$exe = Join-Path $Carpeta 'vein.exe'
[void](New-Item -ItemType Directory -Force $Carpeta)
# Un ejecutable abierto no se puede pisar, pero sí renombrar.
Get-ChildItem -LiteralPath $Carpeta -Filter 'vein.exe.*.viejo' | Remove-Item -ErrorAction SilentlyContinue
if (Test-Path -LiteralPath $exe) {
    try { Remove-Item -LiteralPath $exe }
    catch { Rename-Item -LiteralPath $exe "vein.exe.$PID.viejo" }
}
Copy-Item -LiteralPath $Origen $exe

$l = (New-Object -ComObject WScript.Shell).CreateShortcut($acceso)
$l.TargetPath = $exe
$l.WorkingDirectory = $env:USERPROFILE
$l.Description = 'Terminal'
$l.Save()
Set-Clave $ruta @{ '' = $exe }
if ($Explorador) {
    foreach ($m in $menus.Keys) {
        Set-Clave $m @{ '' = 'Abrir en Vein'; 'Icon' = $exe }
        Set-Clave "$m\command" @{ '' = "`"$exe`" `"$($menus[$m])`"" }
    }
}
"Vein instalado en $exe"
