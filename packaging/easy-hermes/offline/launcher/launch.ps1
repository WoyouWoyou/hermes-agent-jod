param(
    [string]$HermesHome,
    [switch]$NoRepair,
    [switch]$Wait
)

$ErrorActionPreference = 'Stop'

function Get-LauncherDirectory {
    if ($PSScriptRoot) {
        return [System.IO.Path]::GetFullPath($PSScriptRoot)
    }
    if ($PSCommandPath) {
        return [System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($PSCommandPath))
    }
    $processPath = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    return [System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($processPath))
}

function Find-Orchestrator {
    $launcherDir = Get-LauncherDirectory
    $candidates = @(
        (Join-Path $launcherDir '..\orchestrators\launch.ps1'),
        (Join-Path $launcherDir 'packaging\easy-hermes\offline\orchestrators\launch.ps1'),
        (Join-Path (Split-Path -Parent $launcherDir) 'packaging\easy-hermes\offline\orchestrators\launch.ps1')
    )

    foreach ($candidate in $candidates) {
        $resolved = [System.IO.Path]::GetFullPath($candidate)
        if (Test-Path -LiteralPath $resolved -PathType Leaf) {
            return $resolved
        }
    }

    $current = [System.IO.DirectoryInfo]::new($launcherDir)
    for ($i = 0; $i -lt 6 -and $current; $i++) {
        $candidate = Join-Path $current.FullName 'packaging\easy-hermes\offline\orchestrators\launch.ps1'
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            return $candidate
        }
        $current = $current.Parent
    }

    throw 'Cannot find packaging\easy-hermes\offline\orchestrators\launch.ps1'
}

function Show-ErrorDialog {
    param([Parameter(Mandatory = $true)][string]$Message)

    Add-Type -AssemblyName System.Windows.Forms
    [System.Windows.Forms.MessageBox]::Show(
        $Message,
        'Easy-Hermes Launcher',
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error
    ) | Out-Null
}

try {
    $orchestrator = Find-Orchestrator
    $arguments = @()
    if ($HermesHome) {
        $arguments += @('-Root', $HermesHome)
    }
    if ($NoRepair) {
        $arguments += '-NoRepair'
    }
    if ($Wait) {
        $arguments += '-Wait'
    }

    & $orchestrator @arguments
}
catch {
    Show-ErrorDialog -Message $_.Exception.Message
    exit 1
}
