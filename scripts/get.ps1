# Downloads the latest release of Vein, checks it and installs it for the current user.
#   irm https://raw.githubusercontent.com/DevModee/Vein/main/scripts/get.ps1 | iex
& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $from = 'https://github.com/DevModee/Vein/releases/latest/download'
    $name = 'vein-windows-x86_64'
    $work = Join-Path ([IO.Path]::GetTempPath()) "vein-$([guid]::NewGuid())"
    New-Item -ItemType Directory $work | Out-Null
    try {
        Write-Host 'Downloading Vein...'
        Invoke-WebRequest "$from/$name.zip" -OutFile "$work\$name.zip" -UseBasicParsing
        Invoke-WebRequest "$from/SHA256SUMS.txt" -OutFile "$work\sums.txt" -UseBasicParsing
        $line = Get-Content "$work\sums.txt" | Where-Object { $_ -match "\s\*?$name\.zip$" }
        $hash = (Get-FileHash "$work\$name.zip" -Algorithm SHA256).Hash
        if (-not $line -or ($line -split '\s+')[0] -ne $hash) { throw 'The download does not match SHA256SUMS.txt. Nothing was installed.' }
        Expand-Archive "$work\$name.zip" $work
        powershell -NoProfile -ExecutionPolicy Bypass -File "$work\$name\scripts\install.ps1"
        if ($LASTEXITCODE) { throw 'The installer failed.' }
    } finally {
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}
