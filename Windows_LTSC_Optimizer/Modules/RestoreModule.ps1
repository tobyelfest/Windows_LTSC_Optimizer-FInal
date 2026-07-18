function Restore-WOBackup {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter(Mandatory)][string]$BackupPath)

    Add-WOFinding -Context $Context -Category 'Restore' -Message "Restoring backup: $BackupPath"
    Get-ChildItem -LiteralPath $BackupPath -Filter '*.reg' | ForEach-Object {
        Invoke-WOAction -Context $Context -Target $_.FullName -Operation 'Import registry backup' -ScriptBlock {
            $output = & reg.exe import $_.FullName 2>&1
            if ($LASTEXITCODE -ne 0) { throw ($output | Out-String) }
        } | Out-Null
    }
    $policySnapshot = Join-Path $BackupPath 'RegistryPolicyValues.json'
    if (Test-Path -LiteralPath $policySnapshot) {
        foreach ($entry in @(Get-Content -LiteralPath $policySnapshot -Raw | ConvertFrom-Json)) {
            $target = "$($entry.Path)\\$($entry.Name)"
            if ($entry.Exists) {
                Invoke-WOAction -Context $Context -Target $target -Operation 'Restore policy registry value' -ScriptBlock {
                    if (-not (Test-WORegistryPath -Path $entry.Path)) { New-Item -Path $entry.Path -Force | Out-Null }
                    New-ItemProperty -LiteralPath $entry.Path -Name $entry.Name -PropertyType $entry.Kind -Value $entry.Value -Force | Out-Null
                } | Out-Null
            }
            elseif ($null -ne (Get-WORegistryValue -Path $entry.Path -Name $entry.Name)) {
                Invoke-WOAction -Context $Context -Target $target -Operation 'Remove policy value absent in backup' -ScriptBlock { Remove-ItemProperty -LiteralPath $entry.Path -Name $entry.Name -ErrorAction Stop } | Out-Null
            }
        }
    }
    $changes = @()
    $journalPath = Join-Path $BackupPath 'Changes.json'
    if (Test-Path -LiteralPath $journalPath) { try { $changes = @(Get-Content -LiteralPath $journalPath -Raw | ConvertFrom-Json -ErrorAction Stop) } catch { Add-WOFinding -Context $Context -Category 'Restore' -Severity Warn -Message "Change journal could not be read; only policy and power-plan restoration will be exact. $($_.Exception.Message)" } }
    $serviceNames = @($changes | Where-Object { $_.Operation -like 'Disable nonessential service*' } | ForEach-Object { if ($_.Target -match '^([^\s(]+)') { $Matches[1] } } | Select-Object -Unique)
    $taskTargets = @($changes | Where-Object { $_.Operation -eq 'Disable application updater task' } | Select-Object -ExpandProperty Target -Unique)
    $startupChanges = @($changes | Where-Object { $_.Operation -eq 'Remove explicitly selected startup entry' })
    $serviceFile = Join-Path $BackupPath 'Services.json'
    if (Test-Path -LiteralPath $serviceFile) {
        $services = @(Get-Content -LiteralPath $serviceFile -Raw | ConvertFrom-Json)
        foreach ($service in $services) {
            if ($serviceNames -notcontains $service.Name) { continue }
            if (-not (Get-Service -Name $service.Name -ErrorAction SilentlyContinue)) { continue }
            $startupType = switch ($service.StartMode) { 'Auto' { 'Automatic' } 'Manual' { 'Manual' } 'Disabled' { 'Disabled' } default { $null } }
            if (-not $startupType) { continue }
            Invoke-WOAction -Context $Context -Target $service.Name -Operation "Restore service startup type to $startupType" -ScriptBlock { Set-Service -Name $service.Name -StartupType $startupType -ErrorAction Stop } | Out-Null
        }
    }
    $taskFile = Join-Path $BackupPath 'ScheduledTasks.json'
    if ((Test-Path -LiteralPath $taskFile) -and (Test-WOCommand -Name Get-ScheduledTask)) {
        foreach ($task in @(Get-Content -LiteralPath $taskFile -Raw | ConvertFrom-Json)) {
            if ($taskTargets -notcontains ($task.TaskPath + $task.TaskName)) { continue }
            $existing = Get-ScheduledTask -TaskName $task.TaskName -TaskPath $task.TaskPath -ErrorAction SilentlyContinue
            if (-not $existing) { continue }
            $operation = if ($task.Enabled) { 'Enable scheduled task' } else { 'Disable scheduled task' }
            Invoke-WOAction -Context $Context -Target ($task.TaskPath + $task.TaskName) -Operation $operation -ScriptBlock {
                if ($task.Enabled) { Enable-ScheduledTask -InputObject $existing -ErrorAction Stop | Out-Null } else { Disable-ScheduledTask -InputObject $existing -ErrorAction Stop | Out-Null }
            } | Out-Null
        }
    }
    foreach ($change in $startupChanges) {
        if ($change.Target -notmatch '^(HKCU|HKLM) Run\\(.+)$') { continue }
        $scope = $Matches[1]
        $name = $Matches[2]
        $path = if ($scope -eq 'HKCU') { 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' } else { 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' }
        Invoke-WOAction -Context $Context -Target $change.Target -Operation 'Restore removed startup Run value' -ScriptBlock {
            if (-not (Test-WORegistryPath -Path $path)) { New-Item -Path $path -Force | Out-Null }
            New-ItemProperty -LiteralPath $path -Name $name -PropertyType String -Value $change.PreviousValue -Force | Out-Null
        } | Out-Null
    }
    $powerFile = Join-Path $BackupPath 'PowerPlan.txt'
    if (Test-Path -LiteralPath $powerFile) {
        $content = Get-Content -LiteralPath $powerFile -Raw
        $match = [regex]::Match($content, '[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}')
        if ($match.Success) { Invoke-WOExternalCommand -Context $Context -FilePath 'powercfg.exe' -Arguments @('/setactive', $match.Value) -Description 'Restore active power scheme' }
    }
}

function Test-WORestoreResult {
    <#
    .SYNOPSIS
    Verifies policy values, framework-changed services/tasks/startup values, and the active power scheme after restore.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter(Mandatory)][string]$BackupPath)
    $checks = [System.Collections.ArrayList]::new()
    $record = {
        param([string]$Area, [string]$Target, [bool]$Passed, [string]$Detail)
        $null = $checks.Add([pscustomobject]@{ Area = $Area; Target = $Target; Passed = $Passed; Detail = $Detail })
    }
    $policySnapshot = Join-Path $BackupPath 'RegistryPolicyValues.json'
    if (Test-Path -LiteralPath $policySnapshot) {
        foreach ($entry in @(Get-Content -LiteralPath $policySnapshot -Raw | ConvertFrom-Json)) {
            $current = Get-WORegistryValue -Path $entry.Path -Name $entry.Name
            $passed = if ($entry.Exists) { $current -eq $entry.Value } else { $null -eq $current }
            & $record 'Registry' "$($entry.Path)\\$($entry.Name)" $passed ("Expected: " + $(if ($entry.Exists) { $entry.Value } else { '<absent>' }))
        }
    }
    $journalPath = Join-Path $BackupPath 'Changes.json'
    $changes = if (Test-Path -LiteralPath $journalPath) { @(Get-Content -LiteralPath $journalPath -Raw | ConvertFrom-Json) } else { @() }
    $serviceSnapshot = if (Test-Path (Join-Path $BackupPath 'Services.json')) { @(Get-Content (Join-Path $BackupPath 'Services.json') -Raw | ConvertFrom-Json) } else { @() }
    foreach ($change in @($changes | Where-Object { $_.Operation -like 'Disable nonessential service*' })) {
        if ($change.Target -notmatch '^([^\s(]+)') { continue }
        $name = $Matches[1]
        $expected = $serviceSnapshot | Where-Object Name -eq $name | Select-Object -First 1
        $current = Get-CimInstance Win32_Service -Filter "Name='$name'" -ErrorAction SilentlyContinue
        & $record 'Service' $name ([bool]($expected -and $current -and $current.StartMode -eq $expected.StartMode)) ("Expected start mode: " + $expected.StartMode)
    }
    $taskSnapshot = if (Test-Path (Join-Path $BackupPath 'ScheduledTasks.json')) { @(Get-Content (Join-Path $BackupPath 'ScheduledTasks.json') -Raw | ConvertFrom-Json) } else { @() }
    foreach ($change in @($changes | Where-Object { $_.Operation -eq 'Disable application updater task' })) {
        $expected = $taskSnapshot | Where-Object { ($_.TaskPath + $_.TaskName) -eq $change.Target } | Select-Object -First 1
        if (-not $expected -or -not (Test-WOCommand -Name Get-ScheduledTask)) { & $record 'ScheduledTask' $change.Target $false 'Backup task state or cmdlet unavailable.'; continue }
        $current = Get-ScheduledTask -TaskName $expected.TaskName -TaskPath $expected.TaskPath -ErrorAction SilentlyContinue
        & $record 'ScheduledTask' $change.Target ([bool]($current -and [bool]$current.Settings.Enabled -eq [bool]$expected.Enabled)) ("Expected enabled: $($expected.Enabled)")
    }
    foreach ($change in @($changes | Where-Object { $_.Operation -eq 'Remove explicitly selected startup entry' })) {
        if ($change.Target -notmatch '^(HKCU|HKLM) Run\\(.+)$') { continue }
        $path = if ($Matches[1] -eq 'HKCU') { 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' } else { 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' }
        $current = Get-WORegistryValue -Path $path -Name $Matches[2]
        & $record 'Startup' $change.Target ($current -eq $change.PreviousValue) 'Restored Run value.'
    }
    $powerContent = if (Test-Path (Join-Path $BackupPath 'PowerPlan.txt')) { Get-Content (Join-Path $BackupPath 'PowerPlan.txt') -Raw } else { '' }
    $powerMatch = [regex]::Match($powerContent, '[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}')
    if ($powerMatch.Success) {
        $active = (& powercfg.exe /getactivescheme 2>&1 | Out-String)
        & $record 'PowerPlan' $powerMatch.Value ($active -match [regex]::Escape($powerMatch.Value)) 'Active scheme matches backup.'
    }
    $failed = @($checks | Where-Object { -not $_.Passed })
    $result = [pscustomobject]@{ Passed = ($failed.Count -eq 0); Checks = @($checks); Failed = $failed }
    if ($result.Passed) { Add-WOFinding -Context $Context -Category 'RestoreValidation' -Message 'Restore validation passed.' }
    else { foreach ($failure in $failed) { Add-WOFinding -Context $Context -Category 'RestoreValidation' -Severity Warn -Message "$($failure.Area) validation failed for $($failure.Target): $($failure.Detail)" } }
    return $result
}
