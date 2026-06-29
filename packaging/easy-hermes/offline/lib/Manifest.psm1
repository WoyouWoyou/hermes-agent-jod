$script:ManifestCache = @{}

function Get-OfflineRootFromModule {
    return [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
}

function Get-DefaultManifestPath {
    return Join-Path (Get-OfflineRootFromModule) 'components.manifest.psd1'
}

function Assert-ManifestShape {
    param(
        [Parameter(Mandatory = $true)]$Manifest,
        [Parameter(Mandatory = $true)][string]$Path
    )

    if (-not ($Manifest -is [hashtable])) {
        throw "Manifest must be a hashtable: $Path"
    }
    if ($Manifest.schema -ne 1) {
        throw "Unsupported manifest schema '$($Manifest.schema)' in $Path"
    }
    if (-not ($Manifest.layout -is [hashtable])) {
        throw "Manifest layout must be a hashtable in $Path"
    }
    if (-not $Manifest.layout.agentRel -or -not $Manifest.layout.venvRel) {
        throw "Manifest layout must define agentRel and venvRel in $Path"
    }
    if (-not ($Manifest.components -is [array])) {
        throw "Manifest components must be an array in $Path"
    }

    $ids = @{}
    foreach ($component in $Manifest.components) {
        if (-not ($component -is [hashtable])) {
            throw "Each manifest component must be a hashtable in $Path"
        }
        foreach ($field in @('id', 'kind', 'rel')) {
            if (-not $component.ContainsKey($field) -or [string]::IsNullOrWhiteSpace([string]$component[$field])) {
                throw "Component is missing '$field' in $Path"
            }
        }
        if ($ids.ContainsKey($component.id)) {
            throw "Duplicate component id '$($component.id)' in $Path"
        }
        $ids[$component.id] = $true
    }
}

function Get-Manifest {
    param([string]$ManifestPath)

    if (-not $ManifestPath) {
        $ManifestPath = Get-DefaultManifestPath
    }

    $resolved = [System.IO.Path]::GetFullPath($ManifestPath)
    if (-not (Test-Path -LiteralPath $resolved -PathType Leaf)) {
        throw "Manifest not found: $resolved"
    }

    if (-not $script:ManifestCache.ContainsKey($resolved)) {
        $manifest = Import-PowerShellDataFile -LiteralPath $resolved
        Assert-ManifestShape -Manifest $manifest -Path $resolved
        $script:ManifestCache[$resolved] = $manifest
    }

    return $script:ManifestCache[$resolved]
}

function Get-Components {
    param(
        [string]$Kind,
        [Nullable[bool]]$Optional,
        [string]$ManifestPath
    )

    $components = @(Get-Manifest -ManifestPath $ManifestPath).components
    if ($Kind) {
        $components = @($components | Where-Object { $_.kind -eq $Kind })
    }
    if ($null -ne $Optional) {
        $components = @($components | Where-Object { [bool]$_.optional -eq $Optional.Value })
    }
    return $components
}

function Get-Component {
    param(
        [Parameter(Mandatory = $true)][string]$Id,
        [string]$ManifestPath
    )

    $component = @(Get-Manifest -ManifestPath $ManifestPath).components | Where-Object { $_.id -eq $Id } | Select-Object -First 1
    if (-not $component) {
        throw "Unknown manifest component id: $Id"
    }
    return $component
}

Export-ModuleMember -Function Get-Manifest, Get-Components, Get-Component, Get-DefaultManifestPath
