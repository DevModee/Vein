<#
Instala Vein para el usuario actual, sin permisos de administrador.

  .\scripts\install.ps1                      menú Inicio, "vein" en Win+R y "Abrir en Vein" en el clic derecho
  .\scripts\install.ps1 -SinExplorador       lo mismo, sin tocar el clic derecho
  .\scripts\install.ps1 -Carpeta D:\Apps\Vein
  .\scripts\install.ps1 -Desinstalar         saca todo; la sesión guardada queda
#>
param(
    [string]$Origen = (Join-Path $PSScriptRoot '..\build\vein.exe'),
    [string]$Carpeta = (Join-Path $env:LOCALAPPDATA 'Programs\Vein'),
    [switch]$SinExplorador,
    [switch]$Desinstalar
)
$ErrorActionPreference = 'Stop'

$acceso = Join-Path ([Environment]::GetFolderPath('Programs')) 'Vein.lnk'
$ruta = 'Software\Microsoft\Windows\CurrentVersion\App Paths\vein.exe'
$menus = @{ 'Software\Classes\Directory\shell\Vein' = '%1'; 'Software\Classes\Directory\Background\shell\Vein' = '%V' }
$letras = Join-Path $PSScriptRoot '..\assets\fonts'
$destinoLetras = Join-Path $env:LOCALAPPDATA 'Vein\fonts'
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
    if (Test-Path -LiteralPath $destinoLetras) { Remove-Item -LiteralPath $destinoLetras -Recurse }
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
[void](New-Item -ItemType Directory -Force $destinoLetras)
# Con Vein abierto las letras están en uso, y si ya son las mismas no hace falta copiarlas.
foreach ($f in Get-ChildItem -LiteralPath $letras -File) {
    $d = Join-Path $destinoLetras $f.Name
    if (-not (Test-Path -LiteralPath $d) -or (Get-Item -LiteralPath $d).Length -ne $f.Length) { Copy-Item -LiteralPath $f.FullName $d }
}

$l = (New-Object -ComObject WScript.Shell).CreateShortcut($acceso)
$l.TargetPath = $exe
$l.WorkingDirectory = $env:USERPROFILE
$l.Description = 'Terminal'
$l.Save()
Set-Clave $ruta @{ '' = $exe }
foreach ($m in $menus.Keys) {
    if ($SinExplorador) { $hkcu.DeleteSubKeyTree($m, $false) }
    else {
        Set-Clave $m @{ '' = 'Abrir en Vein'; 'Icon' = $exe }
        Set-Clave "$m\command" @{ '' = "`"$exe`" `"$($menus[$m])`"" }
    }
}
"Vein instalado en $exe"
