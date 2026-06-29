param(
    [Parameter(Mandatory = $true)][string]$OutputRoot,
    [string]$SourceRoot,
    [string]$PrebuiltRoot,
    [string[]]$Only,
    [string[]]$Skip,
    [switch]$DryRun,
    [switch]$SmokeTest,
    [switch]$Zip
)

$ErrorActionPreference = 'Stop'

$offlineRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$libRoot = Join-Path $offlineRoot 'lib'
Import-Module (Join-Path $libRoot 'Manifest.psm1') -Force
Import-Module (Join-Path $libRoot 'Paths.psm1') -Force
Import-Module (Join-Path $libRoot 'HermesAdapter.psm1') -Force -WarningAction SilentlyContinue
Import-Module (Join-Path $libRoot 'VenvEngine.psm1') -Force -WarningAction SilentlyContinue
Import-Module (Join-Path $libRoot 'Checksum.psm1') -Force

function Get-RepoRoot {
    if ($SourceRoot) {
        return [System.IO.Path]::GetFullPath($SourceRoot)
    }

    $current = [System.IO.DirectoryInfo]::new($PSScriptRoot)
    while ($current) {
        if (Test-Path -LiteralPath (Join-Path $current.FullName 'pyproject.toml') -PathType Leaf) {
            return $current.FullName
        }
        $current = $current.Parent
    }

    throw 'Cannot infer SourceRoot; pass -SourceRoot.'
}

function Resolve-BuildOrder {
    param(
        [string[]]$Only,
        [string[]]$Skip
    )

    $components = @(Get-Manifest).components
    $byId = @{}
    foreach ($component in $components) {
        $byId[$component.id] = $component
    }

    $selected = @{}
    if ($Only -and $Only.Count -gt 0) {
        foreach ($id in $Only) {
            if (-not $byId.ContainsKey($id)) {
                throw "Unknown -Only component: $id"
            }
            $selected[$id] = $true
        }
    }
    else {
        foreach ($component in $components) {
            $selected[$component.id] = $true
        }
    }

    foreach ($id in @($Skip)) {
        if ($id) {
            [void]$selected.Remove($id)
        }
    }

    $visited = @{}
    $visiting = @{}
    $order = @()

    function Visit {
        param([string]$Id)

        if (-not $selected.ContainsKey($Id)) {
            return
        }
        if ($visited.ContainsKey($Id)) {
            return
        }
        if ($visiting.ContainsKey($Id)) {
            throw "Cycle in manifest dependencies at component: $Id"
        }

        $visiting[$Id] = $true
        foreach ($dep in @($byId[$Id].depends)) {
            if ($dep) {
                Visit -Id $dep
            }
        }
        [void]$visiting.Remove($Id)
        $visited[$Id] = $true
        $script:BuildOrderBuffer += @($byId[$Id])
    }

    $script:BuildOrderBuffer = @()
    foreach ($component in $components) {
        if ($selected.ContainsKey($component.id)) {
            Visit -Id $component.id
        }
    }

    $order = $script:BuildOrderBuffer
    Remove-Variable -Name BuildOrderBuffer -Scope Script -ErrorAction SilentlyContinue
    return $order
}

function Copy-DirectoryClean {
    param(
        [Parameter(Mandatory = $true)][string]$Source,
        [Parameter(Mandatory = $true)][string]$Destination
    )

    if (Test-Path -LiteralPath $Destination) {
        Remove-Item -LiteralPath $Destination -Recurse -Force
    }
    New-Item -ItemType Directory -Force -Path $Destination | Out-Null
    Copy-Item -Path (Join-Path $Source '*') -Destination $Destination -Recurse -Force
}

function Copy-SourceTree {
    param(
        [Parameter(Mandatory = $true)][string]$RepoRoot,
        [Parameter(Mandatory = $true)][string]$Destination
    )

    if (Test-Path -LiteralPath $Destination) {
        Remove-Item -LiteralPath $Destination -Recurse -Force
    }
    New-Item -ItemType Directory -Force -Path $Destination | Out-Null

    $excludeDirs = @('\.git', '\tmp', '\node_modules', '\.venv', '\venv', '\apps\desktop\dist', '\packaging\easy-hermes\offline\launcher')
    $items = Get-ChildItem -LiteralPath $RepoRoot -Force
    foreach ($item in $items) {
        $full = $item.FullName
        $skipItem = $false
        foreach ($pattern in $excludeDirs) {
            if ($full -like "*$pattern*") {
                $skipItem = $true
                break
            }
        }
        if (-not $skipItem) {
            Copy-Item -LiteralPath $full -Destination $Destination -Recurse -Force
        }
    }
}

function Copy-PrebuiltComponent {
    param(
        [Parameter(Mandatory = $true)]$Component,
        [Parameter(Mandatory = $true)]$Layout
    )

    if (-not $PrebuiltRoot) {
        throw "Component '$($Component.id)' requires prebuilt input. Pass -PrebuiltRoot containing '$($Component.rel)'."
    }

    $source = Join-Path ([System.IO.Path]::GetFullPath($PrebuiltRoot)) $Component.rel
    $destination = $Layout.Components[$Component.id]
    if (-not (Test-Path -LiteralPath $source)) {
        throw "Missing prebuilt component '$($Component.id)': $source"
    }
    Copy-DirectoryClean -Source $source -Destination $destination
}

function Write-SeedConfig {
    param([Parameter(Mandatory = $true)]$Layout)

    New-Item -ItemType Directory -Force -Path $Layout.Config | Out-Null
    @'
model:
  provider: cmcc-ai
  default: qwen/qwen3.7-max
  base_url: https://moma.cmecloud.cn/v1
stt:
  local:
    model: small
    language: zh
'@ | Set-Content -LiteralPath (Join-Path $Layout.Config 'config.yaml.seed') -Encoding UTF8

    @'
CMCC_MOMA_API_KEY=
CMCC_MOMA_BASE_URL=https://moma.cmecloud.cn
'@ | Set-Content -LiteralPath (Join-Path $Layout.Config '.env.example') -Encoding UTF8
}

function Invoke-Stage {
    param(
        [Parameter(Mandatory = $true)]$Component,
        [Parameter(Mandatory = $true)]$Layout,
        [Parameter(Mandatory = $true)][string]$RepoRoot
    )

    switch ($Component.id) {
        'source' {
            Copy-SourceTree -RepoRoot $RepoRoot -Destination $Layout.AgentRoot
        }
        'config' {
            Write-SeedConfig -Layout $Layout
        }
        'venv' {
            New-OfflineVenv -Root $Layout.HermesHome | Out-Null
        }
        'app' {
            $desktopDist = Join-Path $RepoRoot 'apps\desktop\dist\win-unpacked'
            if (Test-Path -LiteralPath (Join-Path $desktopDist 'Easy-Hermes.exe') -PathType Leaf) {
                Copy-DirectoryClean -Source $desktopDist -Destination $Layout.App
            }
            else {
                Copy-PrebuiltComponent -Component $Component -Layout $Layout
            }
        }
        default {
            Copy-PrebuiltComponent -Component $Component -Layout $Layout
        }
    }
}

function Copy-OfflineFramework {
    param([Parameter(Mandatory = $true)]$Layout)

    $destination = Join-Path $Layout.HermesHome 'packaging\easy-hermes\offline'
    if (Test-Path -LiteralPath $destination) {
        Remove-Item -LiteralPath $destination -Recurse -Force
    }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destination) | Out-Null
    Copy-DirectoryClean -Source $offlineRoot -Destination $destination
}

function New-OfflineZip {
    param([Parameter(Mandatory = $true)]$Layout)

    $zipPath = "$($Layout.HermesHome.TrimEnd('\')).zip"
    if (Test-Path -LiteralPath $zipPath) {
        Remove-Item -LiteralPath $zipPath -Force
    }
    Compress-Archive -LiteralPath (Join-Path $Layout.HermesHome '*') -DestinationPath $zipPath -Force
    return $zipPath
}

$resolvedOutput = [System.IO.Path]::GetFullPath($OutputRoot)
$layout = Resolve-Layout -Root $resolvedOutput
$repoRoot = Get-RepoRoot
$order = Resolve-BuildOrder -Only $Only -Skip $Skip

if ($SmokeTest -or $DryRun) {
    [pscustomobject]@{
        ok         = $true
        outputRoot = $layout.HermesHome
        sourceRoot = $repoRoot
        order      = @($order | ForEach-Object { $_.id })
    }
    return
}

New-Item -ItemType Directory -Force -Path $layout.HermesHome | Out-Null
Copy-OfflineFramework -Layout $layout

foreach ($component in $order) {
    Write-Host "[build] $($component.id)"
    Invoke-Stage -Component $component -Layout $layout -RepoRoot $repoRoot
}

$markerReady = (Test-HermesSourceRoot -Path $layout.AgentRoot) -and (Test-Path -LiteralPath $layout.VenvPython -PathType Leaf)
if ($markerReady) {
    Ensure-Marker -Root $layout.HermesHome -Force | Out-Null
}
else {
    Write-Host '[build] marker skipped; source root or venv python is not present yet'
}
Write-ManifestHashes -Root $layout.HermesHome | Out-Null

if ($Zip) {
    New-OfflineZip -Layout $layout | Write-Output
}
else {
    $layout.HermesHome | Write-Output
}
