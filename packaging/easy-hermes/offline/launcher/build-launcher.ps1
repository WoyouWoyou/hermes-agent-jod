param(
    [string]$OutputPath,
    [string]$IconPath
)

$ErrorActionPreference = 'Stop'

$launcherDir = Split-Path -Parent $PSCommandPath
$source = Join-Path $launcherDir 'launch.ps1'

if (-not $OutputPath) {
    $OutputPath = Join-Path $launcherDir 'Launcher.exe'
}

if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
    throw "Cannot find launcher source: $source"
}

if (-not (Get-Command Invoke-ps2exe -ErrorAction SilentlyContinue)) {
    if (-not (Get-Module -ListAvailable -Name ps2exe)) {
        throw "ps2exe is not installed. On the connected build machine run: Install-Module ps2exe -Scope CurrentUser"
    }
    Import-Module ps2exe
}

$arguments = @{
    inputFile = $source
    outputFile = $OutputPath
    title = 'Easy-Hermes Launcher'
    product = 'Easy-Hermes Offline Launcher'
    company = 'Easy-Hermes'
    version = '1.0.0'
    noConsole = $true
    requireAdmin = $false
}

if ($IconPath) {
    $arguments.iconFile = $IconPath
}

Invoke-ps2exe @arguments
Write-Host "Launcher built: $OutputPath"
