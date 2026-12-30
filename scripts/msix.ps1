# Build a Windows 11 test package. Its unsigned publisher identity is intentionally
# distinct from any future Store or certificate-signed package.
param(
    [string]$Source = (Join-Path $PSScriptRoot '..\dist\vein-windows-x86_64'),
    [string]$MakeAppx
)
$ErrorActionPreference = 'Stop'
$Source = (Resolve-Path -LiteralPath $Source).Path
$version = [version](Get-Item -LiteralPath "$Source\vein.exe").VersionInfo.FileVersion
$package = Join-Path (Split-Path $Source) 'vein-windows-x86_64-unsigned.msix'
if (!$MakeAppx) {
    $sdk = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows Kits\Installed Roots' -ErrorAction SilentlyContinue).KitsRoot10
    foreach ($root in $sdk, "${env:ProgramFiles(x86)}\Windows Kits\10", "$env:ProgramFiles\Windows Kits\10") {
        if (!$root -or !(Test-Path -LiteralPath "$root\bin")) { continue }
        $MakeAppx = Get-ChildItem "$root\bin\10.*\x64\makeappx.exe" | Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
        if ($MakeAppx) { break }
    }
}
if (!$MakeAppx) { throw 'Install Windows SDK or specify -MakeAppx.' }

function Write-Logo($image, [int]$size, $path) {
    $bitmap = [Drawing.Bitmap]::new($size, $size)
    $graphics = [Drawing.Graphics]::FromImage($bitmap)
    try {
        $graphics.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $graphics.DrawImage($image, 0, 0, $size, $size)
        $bitmap.Save($path, [Drawing.Imaging.ImageFormat]::Png)
    } finally { $graphics.Dispose(); $bitmap.Dispose() }
}

$stage = Join-Path ([IO.Path]::GetTempPath()) "vein-msix-$([guid]::NewGuid())"
[void](New-Item -ItemType Directory -Path $stage)
try {
    foreach ($name in 'vein.exe','conpty.dll','OpenConsole.exe','OpenConsoleProxy.dll','assets','LICENSE','conpty-LICENSE.txt') {
        Copy-Item -LiteralPath "$Source\$name" -Destination $stage -Recurse
    }
    [void](New-Item -ItemType Directory -Path "$stage\Public")
    Copy-Item -LiteralPath "$Source\LICENSE" -Destination "$stage\Public\LICENSE.txt"
    $manifest = [IO.File]::ReadAllText("$PSScriptRoot\AppxManifest.xml").Replace('@VERSION@', $version.ToString(3) + '.0')
    [IO.File]::WriteAllText("$stage\AppxManifest.xml", $manifest)
    Add-Type -AssemblyName System.Drawing
    $icon = [Drawing.Image]::FromFile("$PSScriptRoot\..\brand\vein-icon-256.png")
    try {
        Write-Logo $icon 44 "$stage\assets\Square44.png"
        Write-Logo $icon 150 "$stage\assets\Square150.png"
        Write-Logo $icon 50 "$stage\assets\StoreLogo.png"
    } finally { $icon.Dispose() }

    & $MakeAppx pack /d $stage /p $package /o /h SHA256
    if ($LASTEXITCODE) { throw "MakeAppx failed ($LASTEXITCODE)" }
    & $MakeAppx unpack /p $package /d "$stage\verify" /o
    if ($LASTEXITCODE) { throw "MakeAppx unpack failed ($LASTEXITCODE)" }
    foreach ($file in 'vein.exe','OpenConsole.exe','OpenConsoleProxy.dll','conpty.dll','AppxManifest.xml') {
        if ((Get-FileHash -LiteralPath "$stage\$file").Hash -ne (Get-FileHash -LiteralPath "$stage\verify\$file").Hash) {
            throw "Bad MSIX payload: $file"
        }
    }
} finally { Remove-Item -LiteralPath $stage -Recurse -Force }
