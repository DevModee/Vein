# Installs the latest release from GitHub if it is newer than this one. Vein runs it from its own folder.
# Exit codes: 0 already current, 10 updated, 11 another window is updating, 1 failed (see update.log in the data folder).
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$repo = 'https://github.com/DevModee/Vein/releases'
$name = 'vein-windows-x86_64'
$data = Join-Path $env:LOCALAPPDATA 'Vein'
$exe = Join-Path $PSScriptRoot 'vein.exe'

function Write-Result([string]$text) {
    [void](New-Item -ItemType Directory -Force $data)
    Set-Content -LiteralPath (Join-Path $data 'update.log') -Encoding utf8 "$(Get-Date -Format s) $text"
}

$one = New-Object Threading.Mutex $false, 'VeinUpdate'
try { if (-not $one.WaitOne(0)) { exit 11 } } catch [Threading.AbandonedMutexException] { }
$temp = Join-Path ([IO.Path]::GetTempPath()) "vein-update-$([guid]::NewGuid())"
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $have = [version](Get-Item -LiteralPath $exe).VersionInfo.FileVersion
    $latest = Invoke-RestMethod 'https://api.github.com/repos/DevModee/Vein/releases/latest' -UserAgent 'Vein' -TimeoutSec 20
    if ($latest.draft -or $latest.prerelease -or $latest.tag_name -notmatch '^v(\d+\.\d+\.\d+)$') { throw 'Unexpected release tag' }
    $new = [version]$Matches[1]
    if ($new -le $have) { Write-Result "Installed $have, latest $new"; exit 0 }

    [void](New-Item -ItemType Directory $temp)
    $zip = Join-Path $temp "$name.zip"
    $sums = Join-Path $temp 'SHA256SUMS.txt'
    foreach ($f in $zip, $sums) { Invoke-WebRequest "$repo/download/v$new/$(Split-Path $f -Leaf)" -OutFile $f -UseBasicParsing -UserAgent 'Vein' -TimeoutSec 300 }
    $line = @(Get-Content -LiteralPath $sums | Where-Object { $_ -match "^([0-9a-fA-F]{64}) [ *]$name\.zip$" })
    if ($line.Count -ne 1) { throw "SHA256SUMS.txt does not list $name.zip" }
    $digest = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
    $asset = @($latest.assets | Where-Object name -eq "$name.zip")
    if ($asset.Count -ne 1 -or $asset[0].digest -ne "sha256:$digest" -or $digest -ne $line[0].Substring(0, 64)) {
        throw 'Release checksum mismatch'
    }

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $temp)
    $from = Join-Path $temp $name
    $got = [version](Get-Item -LiteralPath (Join-Path $from 'vein.exe')).VersionInfo.FileVersion
    if ($got.ToString(3) -ne $new.ToString(3)) { throw "The release $new brings version $got" }
    foreach ($file in 'OpenConsole.exe', 'conpty.dll', 'scripts\update.ps1', 'scripts\install.ps1') {
        if (-not (Test-Path -LiteralPath (Join-Path $from $file) -PathType Leaf)) { throw 'Incomplete release' }
    }
    # Do not recreate shortcuts or registry entries during an unattended update.
    [void](& (Join-Path $from 'scripts\install.ps1') -Folder $PSScriptRoot -Update)
    Write-Result "Updated from $have to $new"
    exit 10
}
catch {
    # Network exceptions can include temporary download URLs.
    Write-Result "Could not update ($($_.Exception.GetType().Name), line $($_.InvocationInfo.ScriptLineNumber))"
    exit 1
}
finally {
    $one.ReleaseMutex()
    $one.Dispose()
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
}
