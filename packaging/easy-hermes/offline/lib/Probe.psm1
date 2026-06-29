if (-not (Get-Command Get-Component -ErrorAction SilentlyContinue)) {
    Import-Module (Join-Path $PSScriptRoot 'Manifest.psm1') -Force
}
if (-not (Get-Command Resolve-Layout -ErrorAction SilentlyContinue)) {
    Import-Module (Join-Path $PSScriptRoot 'Paths.psm1') -Force
}
if (-not (Get-Command Test-HermesSourceRoot -ErrorAction SilentlyContinue)) {
    Import-Module (Join-Path $PSScriptRoot 'HermesAdapter.psm1') -Force
}

function New-ProbeResult {
    param(
        [Parameter(Mandatory = $true)][string]$Id,
        [Parameter(Mandatory = $true)][bool]$Ok,
        [string]$Reason,
        [string]$Path
    )

    return [pscustomobject]@{
        id     = $Id
        ok     = $Ok
        reason = $Reason
        path   = $Path
    }
}

function Test-VenvPythonProbe {
    param([Parameter(Mandatory = $true)]$Layout)

    if (-not (Test-Path -LiteralPath $Layout.VenvPython -PathType Leaf)) {
        return New-ProbeResult -Id 'venv' -Ok $false -Reason "Missing venv python: $($Layout.VenvPython)" -Path $Layout.VenvPython
    }

    try {
        $output = & $Layout.VenvPython -c "import hermes_cli.main; print('ok')" 2>$null
        if ($LASTEXITCODE -eq 0 -and $output -contains 'ok') {
            return New-ProbeResult -Id 'venv' -Ok $true -Reason 'venv python can import hermes_cli.main' -Path $Layout.VenvPython
        }
        return New-ProbeResult -Id 'venv' -Ok $false -Reason "venv import smoke failed with exit code $LASTEXITCODE" -Path $Layout.VenvPython
    }
    catch {
        return New-ProbeResult -Id 'venv' -Ok $false -Reason $_.Exception.Message -Path $Layout.VenvPython
    }
}

function Test-Component {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [Parameter(Mandatory = $true)][string]$Id
    )

    $layout = Resolve-Layout -Root $Root
    $component = Get-Component -Id $Id
    $basePath = $layout.Components[$Id]
    $probe = $component.probe
    if (-not $probe) {
        return New-ProbeResult -Id $Id -Ok (Test-Path -LiteralPath $basePath) -Reason 'default path probe' -Path $basePath
    }

    switch ([string]$probe.type) {
        'file' {
            $path = Join-Path $basePath ([string]$probe.rel)
            return New-ProbeResult -Id $Id -Ok (Test-Path -LiteralPath $path -PathType Leaf) -Reason "file probe: $path" -Path $path
        }
        'files' {
            $missing = @()
            foreach ($rel in @($probe.rel)) {
                $path = Join-Path $basePath ([string]$rel)
                if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
                    $missing += $path
                }
            }
            return New-ProbeResult -Id $Id -Ok ($missing.Count -eq 0) -Reason ($(if ($missing.Count) { 'missing: ' + ($missing -join '; ') } else { 'all files present' })) -Path $basePath
        }
        'dir' {
            return New-ProbeResult -Id $Id -Ok (Test-Path -LiteralPath $basePath -PathType Container) -Reason "dir probe: $basePath" -Path $basePath
        }
        'hermes-source' {
            return New-ProbeResult -Id $Id -Ok (Test-HermesSourceRoot -Path $basePath) -Reason "hermes source probe: $basePath" -Path $basePath
        }
        'venv-python' {
            return Test-VenvPythonProbe -Layout $layout
        }
        default {
            return New-ProbeResult -Id $Id -Ok $false -Reason "Unknown probe type: $($probe.type)" -Path $basePath
        }
    }
}

function Invoke-OfflineDoctor {
    param([Parameter(Mandatory = $true)][string]$Root)

    return Invoke-HermesDoctor -Root $Root
}

function Invoke-ComponentDoctor {
    param([Parameter(Mandatory = $true)][string]$Root)

    $manifest = Get-Manifest
    $results = @()
    foreach ($component in $manifest.components) {
        $results += Test-Component -Root $Root -Id $component.id
    }
    return $results
}

Export-ModuleMember -Function Test-Component, Invoke-OfflineDoctor, Invoke-ComponentDoctor
