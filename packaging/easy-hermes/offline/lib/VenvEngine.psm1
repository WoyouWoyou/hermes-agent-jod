if (-not (Get-Command Resolve-Layout -ErrorAction SilentlyContinue)) {
    Import-Module (Join-Path $PSScriptRoot 'Paths.psm1') -Force
}
if (-not (Get-Command Get-HermesConstants -ErrorAction SilentlyContinue)) {
    Import-Module (Join-Path $PSScriptRoot 'HermesAdapter.psm1') -Force
}

function Test-Venv {
    param([Parameter(Mandatory = $true)][string]$Root)

    $layout = Resolve-Layout -Root $Root
    if (-not (Test-Path -LiteralPath $layout.VenvPython -PathType Leaf)) {
        return $false
    }

    try {
        $output = & $layout.VenvPython -c "import hermes_cli.main; print('ok')" 2>$null
        return ($LASTEXITCODE -eq 0 -and $output -contains 'ok')
    }
    catch {
        return $false
    }
}

function New-OfflineVenv {
    param([Parameter(Mandatory = $true)][string]$Root)

    $layout = Resolve-Layout -Root $Root
    $constants = Get-HermesConstants

    if (-not (Test-Path -LiteralPath $layout.UvExe -PathType Leaf)) {
        throw "uv.exe is missing: $($layout.UvExe)"
    }
    if (-not (Test-Path -LiteralPath $layout.PythonExe -PathType Leaf)) {
        throw "Portable python is missing: $($layout.PythonExe)"
    }
    if (-not (Test-Path -LiteralPath $layout.Wheelhouse -PathType Container)) {
        throw "Wheelhouse is missing: $($layout.Wheelhouse)"
    }
    if (-not (Test-Path -LiteralPath $layout.AgentRoot -PathType Container)) {
        throw "Agent source root is missing: $($layout.AgentRoot)"
    }

    Push-Location $layout.AgentRoot
    try {
        $env:UV_NO_INDEX = '1'
        $env:UV_OFFLINE = '1'
        $env:PIP_NO_INDEX = '1'

        & $layout.UvExe venv --python $layout.PythonExe --relocatable $layout.Venv
        if ($LASTEXITCODE -ne 0) {
            throw "uv venv failed with exit code $LASTEXITCODE"
        }

        $editable = ".[{0}]" -f (($constants.Extras) -join ',')
        & $layout.UvExe pip install --python $layout.VenvPython --no-index --find-links $layout.Wheelhouse -e $editable
        if ($LASTEXITCODE -ne 0) {
            throw "uv pip install failed with exit code $LASTEXITCODE"
        }
    }
    finally {
        Pop-Location
    }

    return Test-Venv -Root $Root
}

function Repair-OfflineVenv {
    param([Parameter(Mandatory = $true)][string]$Root)

    return New-OfflineVenv -Root $Root
}

Export-ModuleMember -Function New-OfflineVenv, Repair-OfflineVenv, Test-Venv
