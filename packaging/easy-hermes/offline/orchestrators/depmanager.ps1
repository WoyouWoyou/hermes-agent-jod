param(
    [string]$Root,
    [switch]$SmokeTest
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
Import-Module (Join-Path $libRoot 'Checksum.psm1') -Force

function Test-HermesHomeCandidate {
    param([Parameter(Mandatory = $true)][string]$Path)

    return (Test-Path -LiteralPath (Join-Path $Path 'hermes-agent\hermes_cli\main.py') -PathType Leaf)
}

function Resolve-ManagerRoot {
    param([string]$ExplicitRoot)

    if ($ExplicitRoot) {
        return [System.IO.Path]::GetFullPath($ExplicitRoot)
    }

    $current = [System.IO.DirectoryInfo]::new($PSScriptRoot)
    for ($i = 0; $i -lt 8 -and $current; $i++) {
        if (Test-HermesHomeCandidate -Path $current.FullName) {
            return $current.FullName
        }
        $current = $current.Parent
    }

    return (Get-Location).Path
}

function Get-ComponentRows {
    param([Parameter(Mandatory = $true)][string]$ResolvedRoot)

    $rows = @()
    foreach ($component in (Get-Manifest).components) {
        $result = Test-Component -Root $ResolvedRoot -Id $component.id
        $rows += [pscustomobject]@{
            Id       = $component.id
            Kind     = $component.kind
            Optional = [bool]$component.optional
            Status   = if ($result.ok) { 'OK' } else { 'Missing/Failed' }
            Reason   = $result.reason
            Path     = $result.path
        }
    }
    return $rows
}

function Update-GridRows {
    param(
        [Parameter(Mandatory = $true)]$Grid,
        [Parameter(Mandatory = $true)][string]$ResolvedRoot
    )

    $Grid.Rows.Clear()
    foreach ($row in (Get-ComponentRows -ResolvedRoot $ResolvedRoot)) {
        $index = $Grid.Rows.Add($row.Id, $row.Kind, $row.Optional, $row.Status, $row.Reason, $row.Path)
        if ($row.Status -ne 'OK') {
            $Grid.Rows[$index].DefaultCellStyle.BackColor = [System.Drawing.Color]::MistyRose
        }
    }
}

$resolvedRoot = Resolve-ManagerRoot -ExplicitRoot $Root

if ($SmokeTest) {
    $rows = Get-ComponentRows -ResolvedRoot $resolvedRoot
    [pscustomobject]@{
        ok         = $true
        root       = $resolvedRoot
        components = @($rows).Count
    }
    return
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

[System.Windows.Forms.Application]::EnableVisualStyles()

$form = New-Object System.Windows.Forms.Form
$form.Text = 'Easy-Hermes Dependency Manager'
$form.StartPosition = 'CenterScreen'
$form.Width = 1120
$form.Height = 720
$form.MinimumSize = New-Object System.Drawing.Size(900, 560)

$rootLabel = New-Object System.Windows.Forms.Label
$rootLabel.Text = "Root: $resolvedRoot"
$rootLabel.AutoSize = $true
$rootLabel.Left = 12
$rootLabel.Top = 14
$rootLabel.Anchor = 'Top,Left,Right'
$form.Controls.Add($rootLabel)

$grid = New-Object System.Windows.Forms.DataGridView
$grid.Left = 12
$grid.Top = 48
$grid.Width = 1080
$grid.Height = 540
$grid.Anchor = 'Top,Bottom,Left,Right'
$grid.AllowUserToAddRows = $false
$grid.AllowUserToDeleteRows = $false
$grid.ReadOnly = $true
$grid.SelectionMode = 'FullRowSelect'
$grid.AutoSizeColumnsMode = 'Fill'
@('Id', 'Kind', 'Optional', 'Status', 'Reason', 'Path') | ForEach-Object {
    [void]$grid.Columns.Add($_, $_)
}
$grid.Columns['Id'].FillWeight = 70
$grid.Columns['Kind'].FillWeight = 80
$grid.Columns['Optional'].FillWeight = 60
$grid.Columns['Status'].FillWeight = 90
$grid.Columns['Reason'].FillWeight = 180
$grid.Columns['Path'].FillWeight = 320
$form.Controls.Add($grid)

$status = New-Object System.Windows.Forms.Label
$status.Text = 'Ready'
$status.Left = 12
$status.Top = 602
$status.Width = 850
$status.Height = 24
$status.Anchor = 'Bottom,Left,Right'
$form.Controls.Add($status)

$refreshButton = New-Object System.Windows.Forms.Button
$refreshButton.Text = 'Refresh'
$refreshButton.Left = 12
$refreshButton.Top = 636
$refreshButton.Width = 120
$refreshButton.Anchor = 'Bottom,Left'
$form.Controls.Add($refreshButton)

$repairButton = New-Object System.Windows.Forms.Button
$repairButton.Text = 'Repair venv'
$repairButton.Left = 144
$repairButton.Top = 636
$repairButton.Width = 120
$repairButton.Anchor = 'Bottom,Left'
$form.Controls.Add($repairButton)

$integrityButton = New-Object System.Windows.Forms.Button
$integrityButton.Text = 'Verify integrity'
$integrityButton.Left = 276
$integrityButton.Top = 636
$integrityButton.Width = 130
$integrityButton.Anchor = 'Bottom,Left'
$form.Controls.Add($integrityButton)

$doctorButton = New-Object System.Windows.Forms.Button
$doctorButton.Text = 'Run doctor'
$doctorButton.Left = 418
$doctorButton.Top = 636
$doctorButton.Width = 120
$doctorButton.Anchor = 'Bottom,Left'
$form.Controls.Add($doctorButton)

$closeButton = New-Object System.Windows.Forms.Button
$closeButton.Text = 'Close'
$closeButton.Left = 972
$closeButton.Top = 636
$closeButton.Width = 120
$closeButton.Anchor = 'Bottom,Right'
$form.Controls.Add($closeButton)

$refreshButton.Add_Click({
    try {
        $status.Text = 'Refreshing...'
        Update-GridRows -Grid $grid -ResolvedRoot $resolvedRoot
        $status.Text = 'Refresh complete'
    }
    catch {
        $status.Text = $_.Exception.Message
    }
})

$repairButton.Add_Click({
    try {
        $status.Text = 'Repairing venv...'
        Repair-OfflineVenv -Root $resolvedRoot | Out-Null
        Update-GridRows -Grid $grid -ResolvedRoot $resolvedRoot
        $status.Text = 'venv repair complete'
    }
    catch {
        $status.Text = $_.Exception.Message
    }
})

$integrityButton.Add_Click({
    try {
        $status.Text = 'Verifying integrity...'
        $messages = @()
        foreach ($component in (Get-Manifest).components) {
            if ($component.checksum -eq 'none') {
                continue
            }
            $result = Test-Integrity -Root $resolvedRoot -Component $component.id
            if (-not $result.ok) {
                $messages += "$($result.id): $($result.reason)"
            }
        }
        if ($messages.Count -eq 0) {
            $status.Text = 'Integrity OK'
        }
        else {
            $status.Text = $messages -join ' | '
        }
    }
    catch {
        $status.Text = $_.Exception.Message
    }
})

$doctorButton.Add_Click({
    try {
        $status.Text = 'Running Hermes doctor...'
        $exitCode = Invoke-OfflineDoctor -Root $resolvedRoot
        $status.Text = "Doctor exit code: $exitCode"
    }
    catch {
        $status.Text = $_.Exception.Message
    }
})

$closeButton.Add_Click({ $form.Close() })

Update-GridRows -Grid $grid -ResolvedRoot $resolvedRoot
[void]$form.ShowDialog()
