function Get-WOHealthCounterValue {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Counter)
    try { return [math]::Round((Get-Counter -Counter $Counter -MaxSamples 1 -ErrorAction Stop).CounterSamples[0].CookedValue, 3) } catch { return $null }
}

function Get-WOSystemHealth {
    <#
    .SYNOPSIS
    Collects a read-only system health snapshot and an explainable 0-100 readiness score.
    .DESCRIPTION
    Unknown telemetry is not penalized. The score highlights capacity and protection risks; it is not a benchmark score.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)

    $score = 100
    $components = [System.Collections.ArrayList]::new()
    $recommendations = [System.Collections.ArrayList]::new()
    $os = Get-CimInstance Win32_OperatingSystem
    $availableMemoryMB = [math]::Round($os.FreePhysicalMemory / 1KB)
    $commitUsedMB = [math]::Round(($os.TotalVirtualMemorySize - $os.FreeVirtualMemory) / 1KB)
    $cpuIdle = Get-WOHealthCounterValue -Counter '\Processor Information(_Total)\% Idle Time'
    $systemVolume = if (Test-WOCommand -Name Get-Volume) { Get-Volume -DriveLetter C -ErrorAction SilentlyContinue } else { $null }
    $freePercent = if ($systemVolume -and $systemVolume.Size -gt 0) { [math]::Round(($systemVolume.SizeRemaining / $systemVolume.Size) * 100, 1) } else { $null }
    $trimText = (& fsutil.exe behavior query DisableDeleteNotify 2>&1 | Out-String)
    $trimEnabled = -not ($trimText -match 'NTFS\s+DisableDeleteNotify\s+=\s+1')
    $updateService = Get-CimInstance Win32_Service -Filter "Name='wuauserv'" -ErrorAction SilentlyContinue
    $defenderService = Get-CimInstance Win32_Service -Filter "Name='WinDefend'" -ErrorAction SilentlyContinue
    $physicalDisks = @($Context.Hardware.Storage.PhysicalDisks)
    $unhealthyDisks = @($physicalDisks | Where-Object { $_.HealthStatus -and $_.HealthStatus -ne 'Healthy' })
    $startupEntries = @(Get-WOStartupEntries)
    $taskCount = if (Test-WOCommand -Name Get-ScheduledTask) { @(Get-ScheduledTask -ErrorAction SilentlyContinue).Count } else { $null }
    $runningServices = @(Get-Service | Where-Object Status -eq 'Running').Count
    $runningProcesses = @(Get-Process).Count
    $powerPlan = (& powercfg.exe /getactivescheme 2>&1 | Out-String).Trim()

    if ($availableMemoryMB -lt 1024) { $score -= 15; $null = $recommendations.Add('Very low available memory. Close high-memory workloads before streaming, gaming, Docker builds, or local inference.') }
    elseif ($availableMemoryMB -lt 2048 -and $Context.Hardware.Memory.TotalGB -le 8) { $score -= 6; $null = $recommendations.Add('Limited free memory on an 8 GB system. Keep workloads serialized and retain a system-managed pagefile.') }
    if ($freePercent -ne $null -and $freePercent -lt 10) { $score -= 15; $null = $recommendations.Add('System volume is below 10% free space; reclaim space before performance work.') }
    elseif ($freePercent -ne $null -and $freePercent -lt 15) { $score -= 7; $null = $recommendations.Add('System volume is below 15% free space; preserve SSD free capacity.') }
    if (-not $trimEnabled) { $score -= 10; $null = $recommendations.Add('NTFS TRIM appears disabled. The Storage module can safely enable it on a supported NVMe system.') }
    if ($unhealthyDisks.Count -gt 0) { $score -= 20; $null = $recommendations.Add('A physical disk reports non-healthy status. Address storage health before optimizing software.') }
    if ($updateService -and $updateService.StartMode -eq 'Disabled') { $score -= 10; $null = $recommendations.Add('Windows Update service is disabled. Re-enable it to preserve security and servicing reliability.') }
    if ($defenderService -and $defenderService.StartMode -eq 'Disabled') { $score -= 20; $null = $recommendations.Add('Microsoft Defender service is disabled. Restore a supported endpoint-protection configuration.') }
    $score = [Math]::Max(0, [Math]::Min(100, $score))

    foreach ($entry in @(
        [pscustomobject]@{ Name = 'CPU idle'; Value = $cpuIdle; Unit = '%' },
        [pscustomobject]@{ Name = 'Available memory'; Value = $availableMemoryMB; Unit = 'MB' },
        [pscustomobject]@{ Name = 'Commit used'; Value = $commitUsedMB; Unit = 'MB' },
        [pscustomobject]@{ Name = 'System volume free'; Value = $freePercent; Unit = '%' },
        [pscustomobject]@{ Name = 'TRIM enabled'; Value = $trimEnabled; Unit = '' },
        [pscustomobject]@{ Name = 'Running processes'; Value = $runningProcesses; Unit = '' },
        [pscustomobject]@{ Name = 'Running services'; Value = $runningServices; Unit = '' },
        [pscustomobject]@{ Name = 'Startup entries'; Value = $startupEntries.Count; Unit = '' },
        [pscustomobject]@{ Name = 'Scheduled tasks'; Value = $taskCount; Unit = '' },
        [pscustomobject]@{ Name = 'Power plan'; Value = $powerPlan; Unit = '' },
        [pscustomobject]@{ Name = 'Windows Update state'; Value = if ($updateService) { "$($updateService.State)/$($updateService.StartMode)" } else { 'Not found' }; Unit = '' },
        [pscustomobject]@{ Name = 'Defender state'; Value = if ($defenderService) { "$($defenderService.State)/$($defenderService.StartMode)" } else { 'Not found' }; Unit = '' }
    )) { $null = $components.Add($entry) }
    $health = [pscustomobject]@{ Score = $score; AssessedAtUtc = (Get-Date).ToUniversalTime().ToString('o'); Components = @($components); Recommendations = @($recommendations); DiskHealth = $physicalDisks; TrimRaw = $trimText.Trim() }
    Add-WOFinding -Context $Context -Category 'Health' -Message "Windows Health Score: $score/100."
    foreach ($recommendation in $recommendations) { Add-WOFinding -Context $Context -Category 'Health' -Severity Warn -Message $recommendation }
    return $health
}
