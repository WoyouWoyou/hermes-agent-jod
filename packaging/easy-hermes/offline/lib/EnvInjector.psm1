if (-not (Get-Command Get-Manifest -ErrorAction SilentlyContinue)) {
    Import-Module (Join-Path $PSScriptRoot 'Manifest.psm1') -Force
}
if (-not (Get-Command Resolve-Layout -ErrorAction SilentlyContinue)) {
    Import-Module (Join-Path $PSScriptRoot 'Paths.psm1') -Force
}
if (-not (Get-Command Get-LandingStrategy -ErrorAction SilentlyContinue)) {
    Import-Module (Join-Path $PSScriptRoot 'HermesAdapter.psm1') -Force
}

function Expand-OfflineEnvValue {
    param(
        [Parameter(Mandatory = $true)][string]$Value,
        [Parameter(Mandatory = $true)]$Layout,
        [string]$Self
    )

    return $Value.Replace('{root}', $Layout.HermesHome).Replace('{self}', $Self)
}

function Add-ExistingPath {
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][System.Collections.Generic.List[string]]$Entries,
        [Parameter(Mandatory = $true)][string]$Path
    )

    if (Test-Path -LiteralPath $Path) {
        $Entries.Add([System.IO.Path]::GetFullPath($Path))
    }
}

function Get-OfflineEnv {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [ValidateSet('Override', 'Marker')][string]$LandingStrategy = 'Override'
    )

    $layout = Resolve-Layout -Root $Root
    $manifest = Get-Manifest
    $envMap = @{}

    $envMap['HERMES_HOME'] = $layout.HermesHome
    foreach ($key in $manifest.env.Keys) {
        $envMap[$key] = [string]$manifest.env[$key]
    }

    foreach ($component in $manifest.components) {
        if (-not $component.ContainsKey('env')) {
            continue
        }
        $self = $layout.Components[$component.id]
        foreach ($key in $component.env.Keys) {
            $envMap[$key] = Expand-OfflineEnvValue -Value ([string]$component.env[$key]) -Layout $layout -Self $self
        }
    }

    if (-not $envMap.ContainsKey('HF_HOME')) {
        $envMap['HF_HOME'] = $layout.Models
    }
    if (-not $envMap.ContainsKey('PLAYWRIGHT_BROWSERS_PATH')) {
        $envMap['PLAYWRIGHT_BROWSERS_PATH'] = $layout.Playwright
    }
    if (Test-Path -LiteralPath $layout.GitBash -PathType Leaf) {
        $envMap['HERMES_GIT_BASH_PATH'] = $layout.GitBash
    }

    $strategy = Get-LandingStrategy -Root $layout.HermesHome -Preferred $LandingStrategy
    foreach ($key in $strategy.Env.Keys) {
        $envMap[$key] = $strategy.Env[$key]
    }

    $pathEntries = New-Object System.Collections.Generic.List[string]
    Add-ExistingPath -Entries $pathEntries -Path (Join-Path $layout.Venv 'Scripts')
    Add-ExistingPath -Entries $pathEntries -Path $layout.Bin
    Add-ExistingPath -Entries $pathEntries -Path $layout.Python
    Add-ExistingPath -Entries $pathEntries -Path $layout.Node
    Add-ExistingPath -Entries $pathEntries -Path (Join-Path $layout.Node 'bin')
    Add-ExistingPath -Entries $pathEntries -Path $layout.NodeMirror
    Add-ExistingPath -Entries $pathEntries -Path (Join-Path $layout.NodeMirror 'bin')
    Add-ExistingPath -Entries $pathEntries -Path (Join-Path $layout.Git 'cmd')
    Add-ExistingPath -Entries $pathEntries -Path (Join-Path $layout.Git 'bin')
    Add-ExistingPath -Entries $pathEntries -Path (Join-Path $layout.Git 'usr\bin')

    $existingPath = [Environment]::GetEnvironmentVariable('Path', 'Process')
    $envMap['Path'] = (($pathEntries | Select-Object -Unique) + $existingPath) -join [System.IO.Path]::PathSeparator

    return $envMap
}

function Set-ProcessEnv {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [ValidateSet('Override', 'Marker')][string]$LandingStrategy = 'Override'
    )

    $envMap = Get-OfflineEnv -Root $Root -LandingStrategy $LandingStrategy
    foreach ($key in $envMap.Keys) {
        [Environment]::SetEnvironmentVariable($key, [string]$envMap[$key], 'Process')
    }
    return $envMap
}

function Sync-NodeTools {
    param([Parameter(Mandatory = $true)][string]$Root)

    $layout = Resolve-Layout -Root $Root
    if (-not (Test-Path -LiteralPath $layout.NodeTools -PathType Container)) {
        return $false
    }

    New-Item -ItemType Directory -Force -Path $layout.NodeMirror | Out-Null
    Copy-Item -Path (Join-Path $layout.NodeTools '*') -Destination $layout.NodeMirror -Recurse -Force
    return $true
}

function Initialize-OfflineConfig {
    param([Parameter(Mandatory = $true)][string]$Root)

    $layout = Resolve-Layout -Root $Root
    $copied = @()
    $pairs = @(
        @{ Source = Join-Path $layout.Config 'config.yaml.seed'; Destination = Join-Path $layout.HermesHome 'config.yaml' }
        @{ Source = Join-Path $layout.Config '.env.example'; Destination = Join-Path $layout.HermesHome '.env' }
    )

    foreach ($pair in $pairs) {
        if ((Test-Path -LiteralPath $pair.Source -PathType Leaf) -and -not (Test-Path -LiteralPath $pair.Destination)) {
            Copy-Item -LiteralPath $pair.Source -Destination $pair.Destination -Force
            $copied += $pair.Destination
        }
    }

    return $copied
}

Export-ModuleMember -Function Get-OfflineEnv, Set-ProcessEnv, Sync-NodeTools, Initialize-OfflineConfig
