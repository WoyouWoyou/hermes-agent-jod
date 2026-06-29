if (-not (Get-Command Resolve-Layout -ErrorAction SilentlyContinue)) {
    Import-Module (Join-Path $PSScriptRoot 'Paths.psm1') -Force
}

$script:HermesConstants = [ordered]@{
    AgentRel             = 'hermes-agent'                 # apps/desktop/electron/main.cjs:313
    VenvRel              = 'hermes-agent\venv'            # apps/desktop/electron/main.cjs:315
    VenvPythonRel        = 'venv\Scripts\python.exe'      # apps/desktop/electron/main.cjs:1471-1473
    MarkerFileName       = '.hermes-bootstrap-complete'   # apps/desktop/electron/main.cjs:327
    MarkerSchemaVersion  = 1                              # apps/desktop/electron/main.cjs:328
    SourceProbeRel       = 'hermes_cli\main.py'           # apps/desktop/electron/main.cjs:1290-1292
    NodeToolCommand      = 'agent-browser.cmd'            # hermes_cli/dep_ensure.py
    Extras               = @('all', 'voice')              # pyproject.toml extras
    DesktopRootEnv       = 'HERMES_DESKTOP_HERMES_ROOT'   # apps/desktop/electron/main.cjs:2632
    DesktopPythonEnv     = 'HERMES_DESKTOP_PYTHON'        # apps/desktop/electron/main.cjs:1295
}

function Get-HermesConstants {
    return [pscustomobject]$script:HermesConstants
}

function Get-HermesAdapterPaths {
    param([Parameter(Mandatory = $true)][string]$Root)

    $layout = Resolve-Layout -Root $Root
    return [pscustomobject]@{
        HermesHome       = $layout.HermesHome
        AgentRoot        = $layout.AgentRoot
        VenvRoot         = $layout.Venv
        VenvPython       = $layout.VenvPython
        MarkerPath       = Join-Path $layout.AgentRoot $script:HermesConstants.MarkerFileName
        SourceProbe      = Join-Path $layout.AgentRoot $script:HermesConstants.SourceProbeRel
        NodeToolCommand  = Join-Path $layout.NodeMirror $script:HermesConstants.NodeToolCommand
        DesktopRootEnv   = $script:HermesConstants.DesktopRootEnv
        DesktopPythonEnv = $script:HermesConstants.DesktopPythonEnv
    }
}

function Test-HermesSourceRoot {
    param([Parameter(Mandatory = $true)][string]$Path)

    $probe = Join-Path ([System.IO.Path]::GetFullPath($Path)) $script:HermesConstants.SourceProbeRel
    return (Test-Path -LiteralPath $probe -PathType Leaf)
}

function Get-PinnedCommit {
    param([Parameter(Mandatory = $true)][string]$AgentRoot)

    $git = Get-Command git -ErrorAction SilentlyContinue
    if ($git) {
        Push-Location $AgentRoot
        try {
            $resolved = & $git.Source rev-parse HEAD 2>$null
            if ($LASTEXITCODE -eq 0 -and $resolved) {
                return ([string]$resolved).Trim()
            }
        }
        catch {
        }
        finally {
            Pop-Location
        }
    }

    return 'offline'
}

function Write-Marker {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [string]$PinnedCommit,
        [string]$PinnedBranch = 'offline',
        [string]$DesktopVersion = 'offline'
    )

    $paths = Get-HermesAdapterPaths -Root $Root
    if (-not (Test-Path -LiteralPath $paths.AgentRoot -PathType Container)) {
        throw "Cannot write marker because agent root is missing: $($paths.AgentRoot)"
    }

    if (-not $PinnedCommit) {
        $PinnedCommit = Get-PinnedCommit -AgentRoot $paths.AgentRoot
    }
    if (-not $PinnedCommit -or $PinnedCommit.Length -lt 7) {
        $PinnedCommit = 'offline'
    }

    $marker = [ordered]@{
        schemaVersion  = $script:HermesConstants.MarkerSchemaVersion
        pinnedCommit   = $PinnedCommit
        pinnedBranch   = $PinnedBranch
        completedAt    = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffZ')
        desktopVersion = $DesktopVersion
    }

    New-Item -ItemType Directory -Force -Path $paths.AgentRoot | Out-Null
    $marker | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $paths.MarkerPath -Encoding UTF8
    return [pscustomobject]$marker
}

function Read-Marker {
    param([Parameter(Mandatory = $true)][string]$Root)

    $paths = Get-HermesAdapterPaths -Root $Root
    if (-not (Test-Path -LiteralPath $paths.MarkerPath -PathType Leaf)) {
        return $null
    }

    return Get-Content -LiteralPath $paths.MarkerPath -Raw -Encoding UTF8 | ConvertFrom-Json
}

function Test-BootstrapComplete {
    param([Parameter(Mandatory = $true)][string]$Root)

    $paths = Get-HermesAdapterPaths -Root $Root
    $marker = Read-Marker -Root $Root
    if (-not $marker) {
        return $false
    }
    if ($marker.schemaVersion -ne $script:HermesConstants.MarkerSchemaVersion) {
        return $false
    }
    if (-not $marker.pinnedCommit -or ([string]$marker.pinnedCommit).Length -lt 7) {
        return $false
    }
    if (-not (Test-HermesSourceRoot -Path $paths.AgentRoot)) {
        return $false
    }
    if (-not (Test-Path -LiteralPath $paths.VenvPython -PathType Leaf)) {
        return $false
    }
    return $true
}

function Ensure-Marker {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [switch]$Force
    )

    if (-not $Force -and (Test-BootstrapComplete -Root $Root)) {
        return Read-Marker -Root $Root
    }
    return Write-Marker -Root $Root
}

function Get-LandingStrategy {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [ValidateSet('Override', 'Marker')][string]$Preferred = 'Override'
    )

    $paths = Get-HermesAdapterPaths -Root $Root
    if ($Preferred -eq 'Override') {
        return [pscustomobject]@{
            Strategy = 'Override'
            Env      = @{
                HERMES_DESKTOP_HERMES_ROOT = $paths.AgentRoot
                HERMES_DESKTOP_PYTHON      = $paths.VenvPython
            }
        }
    }

    return [pscustomobject]@{
        Strategy = 'ActiveRoot+Marker'
        Env      = @{}
    }
}

function Invoke-HermesDoctor {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [switch]$Json
    )

    $paths = Get-HermesAdapterPaths -Root $Root
    if (-not (Test-Path -LiteralPath $paths.VenvPython -PathType Leaf)) {
        throw "Cannot run doctor because venv python is missing: $($paths.VenvPython)"
    }
    if (-not (Test-HermesSourceRoot -Path $paths.AgentRoot)) {
        throw "Cannot run doctor because agent source root is invalid: $($paths.AgentRoot)"
    }

    $arguments = @('-m', 'hermes_cli.doctor')
    if ($Json) {
        $arguments += '--json'
    }

    Push-Location $paths.AgentRoot
    try {
        & $paths.VenvPython @arguments
        return $LASTEXITCODE
    }
    finally {
        Pop-Location
    }
}

Export-ModuleMember -Function Get-HermesConstants, Get-HermesAdapterPaths, Test-HermesSourceRoot, Write-Marker, Read-Marker, Test-BootstrapComplete, Ensure-Marker, Get-LandingStrategy, Invoke-HermesDoctor
