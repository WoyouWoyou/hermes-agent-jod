if (-not (Get-Command Get-Manifest -ErrorAction SilentlyContinue)) {
    Import-Module (Join-Path $PSScriptRoot 'Manifest.psm1') -Force
}

function Join-OfflinePath {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [Parameter(Mandatory = $true)][string]$RelativePath
    )

    return [System.IO.Path]::GetFullPath((Join-Path $Root $RelativePath))
}

function Resolve-Layout {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [string]$ManifestPath
    )

    $manifest = Get-Manifest -ManifestPath $ManifestPath
    $home = [System.IO.Path]::GetFullPath($Root)
    $componentPaths = [ordered]@{}

    foreach ($component in $manifest.components) {
        $componentPaths[$component.id] = Join-OfflinePath -Root $home -RelativePath $component.rel
    }

    $agentRoot = Join-OfflinePath -Root $home -RelativePath $manifest.layout.agentRel
    $venvRoot = Join-OfflinePath -Root $home -RelativePath $manifest.layout.venvRel

    return [pscustomobject]@{
        HermesHome  = $home
        ManifestPath = if ($ManifestPath) { [System.IO.Path]::GetFullPath($ManifestPath) } else { Get-DefaultManifestPath }
        AgentRoot   = $agentRoot
        Venv        = $venvRoot
        VenvPython  = Join-OfflinePath -Root $venvRoot -RelativePath 'Scripts\python.exe'
        App         = $componentPaths['app']
        AppExe      = Join-OfflinePath -Root $componentPaths['app'] -RelativePath 'Easy-Hermes.exe'
        Python      = $componentPaths['python']
        PythonExe   = Join-OfflinePath -Root $componentPaths['python'] -RelativePath 'python.exe'
        Node        = $componentPaths['node']
        NodeExe     = Join-OfflinePath -Root $componentPaths['node'] -RelativePath 'node.exe'
        Git         = $componentPaths['git']
        GitBash     = Join-OfflinePath -Root $componentPaths['git'] -RelativePath 'bin\bash.exe'
        Bin         = $componentPaths['bin']
        UvExe       = Join-OfflinePath -Root $componentPaths['bin'] -RelativePath 'uv.exe'
        Wheelhouse  = $componentPaths['wheelhouse']
        NodeTools   = $componentPaths['node-tools']
        NodeMirror  = Join-OfflinePath -Root $home -RelativePath 'node'
        Models      = Join-OfflinePath -Root $home -RelativePath 'models'
        HuggingFace = $componentPaths['whisper']
        Playwright  = $componentPaths['playwright']
        Config      = $componentPaths['config']
        Logs        = Join-OfflinePath -Root $home -RelativePath 'logs'
        BuildManifest = Join-OfflinePath -Root $home -RelativePath 'build-manifest.json'
        Components  = $componentPaths
    }
}

function Get-ComponentPath {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [Parameter(Mandatory = $true)][string]$Id,
        [string]$ManifestPath
    )

    $layout = Resolve-Layout -Root $Root -ManifestPath $ManifestPath
    if (-not $layout.Components.Contains($Id)) {
        throw "Unknown component path id: $Id"
    }
    return $layout.Components[$Id]
}

Export-ModuleMember -Function Resolve-Layout, Get-ComponentPath, Join-OfflinePath
