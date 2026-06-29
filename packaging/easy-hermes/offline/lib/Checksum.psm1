if (-not (Get-Command Get-Manifest -ErrorAction SilentlyContinue)) {
    Import-Module (Join-Path $PSScriptRoot 'Manifest.psm1') -Force
}
if (-not (Get-Command Resolve-Layout -ErrorAction SilentlyContinue)) {
    Import-Module (Join-Path $PSScriptRoot 'Paths.psm1') -Force
}

function Get-FileSha256 {
    param([Parameter(Mandatory = $true)][string]$Path)

    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $stream = [System.IO.File]::OpenRead($Path)
        try {
            return ([BitConverter]::ToString($sha.ComputeHash($stream))).Replace('-', '').ToLowerInvariant()
        }
        finally {
            $stream.Dispose()
        }
    }
    finally {
        $sha.Dispose()
    }
}

function Get-StringSha256 {
    param([Parameter(Mandatory = $true)][string]$Value)

    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($Value)
        return ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '').ToLowerInvariant()
    }
    finally {
        $sha.Dispose()
    }
}

function Get-RelativePath {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [Parameter(Mandatory = $true)][string]$Path
    )

    $rootFull = [System.IO.Path]::GetFullPath($Root).TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
    $pathFull = [System.IO.Path]::GetFullPath($Path)
    $rootUri = [System.Uri]::new($rootFull)
    $pathUri = [System.Uri]::new($pathFull)
    return [System.Uri]::UnescapeDataString($rootUri.MakeRelativeUri($pathUri).ToString()).Replace('/', '\')
}

function Get-TreeHash {
    param([Parameter(Mandatory = $true)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        throw "Cannot hash missing path: $Path"
    }

    if (Test-Path -LiteralPath $Path -PathType Leaf) {
        return Get-FileSha256 -Path $Path
    }

    $entries = @()
    $files = Get-ChildItem -LiteralPath $Path -File -Recurse -Force | Sort-Object FullName
    foreach ($file in $files) {
        $rel = Get-RelativePath -Root $Path -Path $file.FullName
        $entries += ('{0}`t{1}' -f $rel, (Get-FileSha256 -Path $file.FullName))
    }
    return Get-StringSha256 -Value (($entries -join "`n") + "`n")
}

function Get-ExpectedHashes {
    param([Parameter(Mandatory = $true)][string]$Root)

    $layout = Resolve-Layout -Root $Root
    if (-not (Test-Path -LiteralPath $layout.BuildManifest -PathType Leaf)) {
        return @{}
    }

    $json = Get-Content -LiteralPath $layout.BuildManifest -Raw -Encoding UTF8 | ConvertFrom-Json
    $hashes = @{}
    if ($json.components) {
        foreach ($property in $json.components.PSObject.Properties) {
            $hashes[$property.Name] = $property.Value.sha256
        }
    }
    return $hashes
}

function Test-Integrity {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [Parameter(Mandatory = $true)][string]$Component
    )

    $layout = Resolve-Layout -Root $Root
    $manifestComponent = Get-Component -Id $Component
    $path = $layout.Components[$Component]

    if ($manifestComponent.checksum -eq 'none') {
        return [pscustomobject]@{ id = $Component; ok = $true; reason = 'checksum disabled'; expected = $null; actual = $null; path = $path }
    }
    if (-not (Test-Path -LiteralPath $path)) {
        return [pscustomobject]@{ id = $Component; ok = $false; reason = 'path missing'; expected = $null; actual = $null; path = $path }
    }

    $expected = (Get-ExpectedHashes -Root $Root)[$Component]
    if (-not $expected) {
        return [pscustomobject]@{ id = $Component; ok = $false; reason = 'no expected hash in build-manifest.json'; expected = $null; actual = (Get-TreeHash -Path $path); path = $path }
    }

    $actual = Get-TreeHash -Path $path
    return [pscustomobject]@{ id = $Component; ok = ($actual -eq $expected); reason = 'hash compare'; expected = $expected; actual = $actual; path = $path }
}

function Write-ManifestHashes {
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [string]$OutputPath
    )

    $layout = Resolve-Layout -Root $Root
    if (-not $OutputPath) {
        $OutputPath = $layout.BuildManifest
    }

    $componentHashes = [ordered]@{}
    foreach ($component in (Get-Manifest).components) {
        $path = $layout.Components[$component.id]
        if ($component.checksum -eq 'none') {
            $componentHashes[$component.id] = [ordered]@{ path = $component.rel; checksum = 'none'; sha256 = $null; present = (Test-Path -LiteralPath $path) }
            continue
        }
        $present = Test-Path -LiteralPath $path
        $componentHashes[$component.id] = [ordered]@{
            path     = $component.rel
            checksum = if ($component.checksum) { $component.checksum } else { 'none' }
            sha256   = if ($present -and $component.checksum -eq 'tree') { Get-TreeHash -Path $path } else { $null }
            present  = $present
        }
    }

    $payload = [ordered]@{
        schema      = 1
        generatedAt = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffZ')
        root        = $layout.HermesHome
        components  = $componentHashes
    }

    $parent = Split-Path -Parent $OutputPath
    if ($parent) {
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
    }
    $payload | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $OutputPath -Encoding UTF8
    return $OutputPath
}

Export-ModuleMember -Function Get-TreeHash, Test-Integrity, Write-ManifestHashes
