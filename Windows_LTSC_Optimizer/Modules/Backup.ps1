function Export-WORegistryKey {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter(Mandatory)][string]$RegistryPath, [Parameter(Mandatory)][string]$OutputPath)
    $nativePath = $RegistryPath -replace '^HKLM:', 'HKLM' -replace '^HKCU:', 'HKCU'
    if (-not (Test-WORegistryPath -Path $RegistryPath)) { return }
    $output = & reg.exe export $nativePath $OutputPath /y 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Registry export failed for $RegistryPath. $($output | Out-String)" }
}

function Get-WORegistryValueSnapshot {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Name)
    $entry = [pscustomobject]@{ Path = $Path; Name = $Name; Exists = $false; Value = $null; Kind = 'DWord' }
    if (-not (Test-WORegistryPath -Path $Path)) { return $entry }
    try {
        $property = Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop
        $entry.Exists = $true
        $entry.Value = $property.$Name
        $entry.Kind = [string]((Get-Item -LiteralPath $Path).GetValueKind($Name))
    }
    catch { }
    return $entry
}

function New-WOBackup {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)

    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $directory = Join-Path (Join-Path $Context.RootPath 'Backups') $stamp
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
    $Context.BackupPath = $directory
    Write-WOLog -Context $Context -Level Info -Message "Creating rollback backup at $directory."

    $registryKeys = @(
        'HKLM:\SOFTWARE\Policies\Microsoft\Windows',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run',
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'
    )
    $index = 0
    foreach ($key in $registryKeys) {
        $index++
        try { Export-WORegistryKey -Context $Context -RegistryPath $key -OutputPath (Join-Path $directory ("Registry-$index.reg")) } catch { Write-WOLog -Context $Context -Level Warn -Message $_.Exception.Message }
    }
    $policyValues = @(
        @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR'; Name = 'AllowGameDVR' },
        @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent'; Name = 'DisableWindowsConsumerFeatures' },
        @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent'; Name = 'DisableTailoredExperiencesWithDiagnosticData' },
        @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; Name = 'EnableActivityFeed' },
        @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; Name = 'PublishUserActivities' },
        @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; Name = 'UploadUserActivities' },
        @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AdvertisingInfo'; Name = 'DisabledByGroupPolicy' },
        @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search'; Name = 'AllowCortana' },
        @{ Path = 'HKCU:\Software\Policies\Microsoft\Windows\Explorer'; Name = 'DisableSearchBoxSuggestions' },
        @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection'; Name = 'AllowTelemetry' },
        @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection'; Name = 'DoNotShowFeedbackNotifications' }
    ) | ForEach-Object { Get-WORegistryValueSnapshot -Path $_.Path -Name $_.Name }
    $policyValues | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $directory 'RegistryPolicyValues.json') -Encoding UTF8

    $services = Get-CimInstance Win32_Service | Select-Object Name, DisplayName, StartMode, State, PathName
    $services | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $directory 'Services.json') -Encoding UTF8
    if (Test-WOCommand -Name Get-ScheduledTask) {
        try { Get-ScheduledTask -ErrorAction Stop | Select-Object TaskName, TaskPath, State, @{Name='Enabled';Expression={$_.Settings.Enabled}} | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $directory 'ScheduledTasks.json') -Encoding UTF8 }
        catch { Write-WOLog -Context $Context -Level Warn -Message "Scheduled-task backup skipped: $($_.Exception.Message)" }
    }
    $startup = [pscustomobject]@{
        CurrentUserRun = if (Test-WORegistryPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run') { Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' } else { $null }
        LocalMachineRun = if (Test-WORegistryPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run') { Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' } else { $null }
        UserStartupFolder = @(Get-ChildItem (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup') -ErrorAction SilentlyContinue | Select-Object Name, FullName, Length, LastWriteTime)
        CommonStartupFolder = @(Get-ChildItem (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\StartUp') -ErrorAction SilentlyContinue | Select-Object Name, FullName, Length, LastWriteTime)
    }
    $startup | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $directory 'Startup.json') -Encoding UTF8
    (& powercfg.exe /getactivescheme) | Set-Content -LiteralPath (Join-Path $directory 'PowerPlan.txt') -Encoding UTF8
    $manifest = [pscustomobject]@{ Version = '1.0.0'; CreatedUtc = (Get-Date).ToUniversalTime().ToString('o'); ComputerName = $env:COMPUTERNAME; Profile = $Context.Profile; Hardware = $Context.Hardware }
    $manifest | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath (Join-Path $directory 'Manifest.json') -Encoding UTF8
    $restoreLauncher = @"
param([switch]`$WhatIf)
`$projectRoot = Split-Path -Parent (Split-Path -Parent `$PSScriptRoot)
& (Join-Path `$projectRoot 'Restore.ps1') -BackupPath `$PSScriptRoot -WhatIf:`$WhatIf
"@
    Set-Content -LiteralPath (Join-Path $directory 'Restore-ThisBackup.ps1') -Value $restoreLauncher -Encoding UTF8
    Write-WOLog -Context $Context -Level Info -Message 'Rollback backup created successfully.'
    return $directory
}

function Test-WOBackupIntegrity {
    <#
    .SYNOPSIS
    Verifies that a framework backup contains the required readable artifacts before optimization continues.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter(Mandatory)][string]$BackupPath)
    $required = @('Manifest.json', 'Services.json', 'Startup.json', 'PowerPlan.txt', 'RegistryPolicyValues.json', 'Restore-ThisBackup.ps1')
    $failures = [System.Collections.ArrayList]::new()
    foreach ($name in $required) {
        $path = Join-Path $BackupPath $name
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { $null = $failures.Add("Missing $name"); continue }
        if ($name -like '*.json') { try { Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -ErrorAction Stop | Out-Null } catch { $null = $failures.Add("Unreadable $name") } }
    }
    $registryExports = @(Get-ChildItem -LiteralPath $BackupPath -Filter 'Registry-*.reg' -ErrorAction SilentlyContinue)
    if ($registryExports.Count -eq 0) { $null = $failures.Add('No registry export was created.') }
    if ($failures.Count -gt 0) { throw "Backup integrity validation failed: $($failures -join '; ')" }
    Add-WOFinding -Context $Context -Category 'Backup' -Message "Backup integrity validated: $BackupPath."
    return $true
}
