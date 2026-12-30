# Register the installed Vein for this user only. -Restore undoes our own changes.
param(
    [string]$Folder = (Join-Path $env:LOCALAPPDATA 'Programs\Vein'),
    [switch]$Restore
)
$ErrorActionPreference = 'Stop'
$cu = [Microsoft.Win32.Registry]::CurrentUser
$selection = 'Console\%%Startup'
$state = Join-Path $env:LOCALAPPDATA 'Vein\terminal-registration.json'
$terminal = '{3480FB5C-E92A-40B9-9B3B-402037E38C3C}'
$console = '{2EACA947-7F5F-4CFA-BA87-8F7FBEEFBE69}'
$proxy = '{3171DE52-6EFA-4AEF-8A9F-D02BD67E7A4F}'
$interfaces = '{6F23DA90-15C5-4203-9DB0-64E73F1B1B00}', '{E686C757-9A35-4A1C-B3CE-0BCC8B5C69F4}', '{746E6BC0-AB05-4E38-AB14-71E86763141F}'
$classes = 'Software\Classes'
$serverKey = "CLSID\$terminal\LocalServer32"
$hostKey = "CLSID\$console\LocalServer32"
$proxyKey = "CLSID\$proxy\InprocServer32"
$paths = @($serverKey, $hostKey, $proxyKey) + @($interfaces | ForEach-Object { "Interface\$_\ProxyStubClsid32" })

function Undo-Registration {
    if (!(Test-Path -LiteralPath $state)) { return }
    $saved = Get-Content -Raw -LiteralPath $state -Encoding UTF8 | ConvertFrom-Json
    $startup = $cu.CreateSubKey($selection)
    if ($startup.GetValue('DelegationTerminal') -eq $terminal) {
        foreach ($name in 'DelegationTerminal','DelegationConsole') {
            if ($name -eq 'DelegationConsole' -and $startup.GetValue($name) -ne $console) { continue }
            if ($null -eq $saved.$name) { $startup.DeleteValue($name,$false) }
            else { $startup.SetValue($name,[string]$saved.$name) }
        }
    }
    $startup.Close()
    foreach ($entry in $saved.Created) {
        if ($entry.Path -notin $paths) { continue }
        $path = "$classes\$($entry.Path)"
        $key = $cu.OpenSubKey($path,$true)
        if (!$key) { continue }
        if ($key.GetValue('') -eq $entry.Value) {
            $key.DeleteValue('',$false)
            if ($entry.Path -eq $proxyKey -and $key.GetValue('ThreadingModel') -eq 'Both') { $key.DeleteValue('ThreadingModel') }
        }
        $key.Close()
        foreach ($part in $path, (Split-Path $path)) {
            $k = $cu.OpenSubKey($part)
            if (!$k) { continue }
            $empty = !$k.ValueCount -and !$k.SubKeyCount
            $k.Close()
            if ($empty) { $cu.DeleteSubKey($part,$false) }
        }
    }
    Remove-Item -LiteralPath $state
}

if ($Restore) { Undo-Registration; return }
if (![Environment]::Is64BitProcess -or [Environment]::OSVersion.Version.Build -lt 22000) { throw 'Requires 64-bit Windows 11.' }
$Folder = (Resolve-Path -LiteralPath $Folder).Path
foreach ($file in 'vein.exe','conpty.dll','OpenConsole.exe','OpenConsoleProxy.dll') {
    if (!(Test-Path -LiteralPath "$Folder\$file" -PathType Leaf)) { throw "Missing $file" }
    if ($file -ne 'vein.exe') {
        $sig = Get-AuthenticodeSignature -LiteralPath "$Folder\$file"
        if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.GetNameInfo('SimpleName',$false) -ne 'Microsoft Corporation') {
            throw "Unexpected signature on $file"
        }
    }
}
$values = @{}
$values[$serverKey] = '"' + $Folder + '\vein.exe" --handoff'
$values[$hostKey] = '"' + $Folder + '\OpenConsole.exe"'
$values[$proxyKey] = "$Folder\OpenConsoleProxy.dll"
foreach ($id in $interfaces) { $values["Interface\$id\ProxyStubClsid32"] = $proxy }

$startup = $cu.CreateSubKey($selection)
if (Test-Path -LiteralPath $state) {
    $saved = Get-Content -Raw -LiteralPath $state -Encoding UTF8 | ConvertFrom-Json
    if ($saved.Folder -ne $Folder) { throw 'Restore the previous registration first.' }
} else {
    # A registered Windows Terminal already provides the console server and its COM marshaler.
    $packagedHost = Get-AppxPackage -Name Microsoft.WindowsTerminal -ErrorAction Stop
    $created = foreach ($path in $paths) {
        if ($packagedHost -and $path -ne $serverKey) { continue }
        $existing = [Microsoft.Win32.Registry]::ClassesRoot.OpenSubKey($path)
        if ($existing) {
            $value = $existing.GetValue('')
            $existing.Close()
            if ($value -ne $values[$path]) { throw "COM registration already in use: $path" }
            continue
        }
        [pscustomobject]@{ Path=$path; Value=$values[$path] }
    }
    $saved = [pscustomobject]@{
        Folder=$Folder; Created=@($created)
        DelegationConsole=$startup.GetValue('DelegationConsole')
        DelegationTerminal=$startup.GetValue('DelegationTerminal')
    }
    [void](New-Item -ItemType Directory -Force (Split-Path $state))
    $saved | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $state -Encoding UTF8
}
try {
    foreach ($entry in $saved.Created) {
        if ($entry.Path -notin $paths -or $entry.Value -ne $values[$entry.Path]) { throw 'Invalid registration record' }
        $key = $cu.CreateSubKey("$classes\$($entry.Path)")
        if ($null -ne $key.GetValue('') -and $key.GetValue('') -ne $entry.Value) { throw 'COM registration changed' }
        $key.SetValue('', $entry.Value)
        if ($entry.Path -eq $proxyKey) { $key.SetValue('ThreadingModel','Both') }
        $key.Close()
    }
    $startup.SetValue('DelegationTerminal',$terminal)
    $startup.SetValue('DelegationConsole',$console)
} catch { Undo-Registration; throw }
finally { $startup.Close() }
