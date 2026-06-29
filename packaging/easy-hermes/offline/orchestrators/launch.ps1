param(
    [string]$Root,
    [ValidateSet('Override', 'Marker')][string]$LandingStrategy = 'Override',
    [switch]$NoRepair,
    [switch]$Wait,
    [switch]$NoStart,
    [switch]$SkipVenvCheck,
    [switch]$Quiet
)

$ErrorActionPreference = 'Stop'

$offlineRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$libRoot = Join-Path $offlineRoot 'lib'
Import-Module (Join-Path $libRoot 'Manifest.psm1') -Force
Import-Module (Join-Path $libRoot 'Paths.psm1') -Force
Import-Module (Join-Path $libRoot 'HermesAdapter.psm1') -Force -WarningAction SilentlyContinue
Import-Module (Join-Path $libRoot 'EnvInjector.psm1') -Force -WarningAction SilentlyContinue
Import-Module (Join-Path $libRoot 'Probe.psm1') -Force -WarningAction SilentlyContinue
Import-Module (Join-Path $libRoot 'VenvEngine.psm1') -Force -WarningAction SilentlyContinue

function Test-HermesHomeCandidate {
    param([Parameter(Mandatory = $true)][string]$Path)

    return (Test-Path -LiteralPath (Join-Path $Path 'app\Easy-Hermes.exe') -PathType Leaf) -and
           (Test-Path -LiteralPath (Join-Path $Path 'hermes-agent\hermes_cli\main.py') -PathType Leaf)
}

function Resolve-HermesHome {
    param([string]$ExplicitRoot)

    if ($ExplicitRoot) {
        $resolved = [System.IO.Path]::GetFullPath($ExplicitRoot)
        if (Test-HermesHomeCandidate -Path $resolved) {
            return $resolved
        }
        throw "Hermes offline root is invalid: $resolved"
    }

    $current = [System.IO.DirectoryInfo]::new($PSScriptRoot)
    for ($i = 0; $i -lt 8 -and $current; $i++) {
        if (Test-HermesHomeCandidate -Path $current.FullName) {
            return $current.FullName
        }
        $current = $current.Parent
    }

    throw "Cannot locate EasyHermes-Offline root. Pass -Root or keep packaging\easy-hermes\offline inside the bundle."
}

function Start-LauncherTranscript {
    param([Parameter(Mandatory = $true)]$Layout)

    New-Item -ItemType Directory -Force -Path $Layout.Logs | Out-Null
    $logPath = Join-Path $Layout.Logs ("launcher-{0}.log" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
    try {
        Start-Transcript -Path $logPath -Force | Out-Null
    }
    catch {
        "Transcript unavailable: $($_.Exception.Message)" | Set-Content -LiteralPath $logPath -Encoding UTF8
    }
    return $logPath
}

function Write-Step {
    param([string]$Message)

    if (-not $Quiet) {
        Write-Host "[Easy-Hermes] $Message"
    }
}

$logPath = $null
$transcriptStarted = $false

try {
    $resolvedRoot = Resolve-HermesHome -ExplicitRoot $Root
    $layout = Resolve-Layout -Root $resolvedRoot
    $logPath = Start-LauncherTranscript -Layout $layout
    $transcriptStarted = $true

    Write-Step "Root: $($layout.HermesHome)"
    Write-Step 'Injecting offline environment'
    Set-ProcessEnv -Root $layout.HermesHome -LandingStrategy $LandingStrategy | Out-Null

    Write-Step 'Mirroring node tools'
    Sync-NodeTools -Root $layout.HermesHome | Out-Null

    Write-Step 'Seeding missing config files'
    Initialize-OfflineConfig -Root $layout.HermesHome | Out-Null

    if (-not $SkipVenvCheck) {
        Write-Step 'Checking venv'
        $venvProbe = Test-Component -Root $layout.HermesHome -Id 'venv'
        if (-not $venvProbe.ok) {
            if ($NoRepair) {
                throw "venv check failed and repair is disabled: $($venvProbe.reason)"
            }
            Write-Step 'Repairing venv from wheelhouse'
            if (-not (Repair-OfflineVenv -Root $layout.HermesHome)) {
                throw 'venv repair finished but smoke test still failed'
            }
        }
    }
    else {
        Write-Step 'Skipping venv check'
    }

    Write-Step 'Ensuring bootstrap marker'
    Ensure-Marker -Root $layout.HermesHome | Out-Null

    if ($NoStart) {
        Write-Step 'NoStart requested; launch flow verified'
        return [pscustomobject]@{ ok = $true; root = $layout.HermesHome; app = $layout.AppExe; log = $logPath }
    }

    if (-not (Test-Path -LiteralPath $layout.AppExe -PathType Leaf)) {
        throw "Desktop app is missing: $($layout.AppExe)"
    }

    Write-Step "Starting $($layout.AppExe)"
    $process = Start-Process -FilePath $layout.AppExe -WorkingDirectory $layout.App -PassThru
    if ($Wait) {
        $process.WaitForExit()
    }
}
catch {
    $message = $_.Exception.Message
    if ($logPath) {
        $message = "$message`r`n`r`nLog: $logPath"
    }
    throw $message
}
finally {
    if ($transcriptStarted) {
        try {
            Stop-Transcript | Out-Null
        }
        catch {
        }
    }
}
