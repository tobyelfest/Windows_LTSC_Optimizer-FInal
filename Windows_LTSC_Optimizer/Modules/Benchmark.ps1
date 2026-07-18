function Get-WOCounterSample {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string[]]$Counter, [Parameter(Mandatory)][int]$SampleSeconds)
    try {
        $sample = Get-Counter -Counter $Counter -SampleInterval $SampleSeconds -MaxSamples 1 -ErrorAction Stop
        $values = @{}
        foreach ($item in $sample.CounterSamples) {
            $key = $item.Path -replace '^\\\\[^\\]+', ''
            $values[$key] = [math]::Round($item.CookedValue, 3)
        }
        return $values
    }
    catch { return @{ Error = $_.Exception.Message } }
}

function Get-WOBootMetric {
    [CmdletBinding()]
    param([int]$EventId)
    try {
        $event = Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-Diagnostics-Performance/Operational'; Id = $EventId } -MaxEvents 1 -ErrorAction Stop
        return [pscustomobject]@{ TimeCreated = $event.TimeCreated; DurationMs = $event.Properties[0].Value }
    }
    catch { return $null }
}

function Get-WOExplorerBenchmarkMetric {
    [CmdletBinding()]
    param()
    $process = Get-Process -Name explorer -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $process) { return [pscustomobject]@{ Present = $false; StartTime = $null; WorkingSetMB = $null; LaunchDurationMs = $null; Note = 'Explorer is not running.' } }
    return [pscustomobject]@{ Present = $true; StartTime = $process.StartTime; WorkingSetMB = [math]::Round($process.WorkingSet64 / 1MB, 1); LaunchDurationMs = $null; Note = 'Launch duration is not measured because restarting Explorer would disrupt the user session.' }
}

function Get-WOTrimBenchmarkMetric {
    [CmdletBinding()]
    param()
    try {
        $raw = (& fsutil.exe behavior query DisableDeleteNotify 2>&1 | Out-String).Trim()
        return [pscustomobject]@{ Enabled = -not ($raw -match 'NTFS\s+DisableDeleteNotify\s+=\s+1'); Raw = $raw }
    }
    catch { return [pscustomobject]@{ Enabled = $null; Raw = $_.Exception.Message } }
}

function Measure-WOBenchmark {
    <#
    .SYNOPSIS
    Captures CPU idle, available memory, commit, services, process count, disk latency, boot/shutdown event data, and gateway ping.
    .DESCRIPTION
    DPC latency requires a specialized tracing tool and is returned as a recommendation rather than a fabricated measurement.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter(Mandatory)][string]$Label, [ValidateRange(1, 60)][int]$SampleSeconds = 5)

    $counterPaths = @('\Processor Information(_Total)\% Idle Time', '\Memory\Available MBytes', '\Memory\Committed Bytes', '\Memory\Commit Limit', '\PhysicalDisk(_Total)\Avg. Disk sec/Transfer', '\PhysicalDisk(_Total)\Current Disk Queue Length')
    $counters = Get-WOCounterSample -Counter $counterPaths -SampleSeconds $SampleSeconds
    $gateway = $null
    try { $gateway = (Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway } | Select-Object -First 1).IPv4DefaultGateway.NextHop } catch { }
    $ping = $null
    if ($gateway) {
        try { $ping = @(Test-Connection -ComputerName $gateway -Count 4 -ErrorAction Stop | Select-Object Address, ResponseTime, Status) } catch { $ping = [pscustomobject]@{ Error = $_.Exception.Message } }
    }
    $os = Get-CimInstance Win32_OperatingSystem
    $totalMemoryMB = [math]::Round($Context.Hardware.Memory.TotalGB * 1024, 1)
    $availableMemoryMB = $counters['\Memory\Available MBytes']
    $trim = Get-WOTrimBenchmarkMetric
    $result = [pscustomobject]@{
        Label = $Label; TimestampUtc = (Get-Date).ToUniversalTime().ToString('o'); SampleSeconds = $SampleSeconds
        CpuIdlePercent = $counters['\Processor Information(_Total)\% Idle Time']
        MemoryAvailableMB = $availableMemoryMB
        MemoryUsedMB = if ($availableMemoryMB -ne $null) { [math]::Round($totalMemoryMB - $availableMemoryMB, 1) } else { $null }
        MemoryUsedPercent = if ($availableMemoryMB -ne $null -and $totalMemoryMB -gt 0) { [math]::Round((1 - ($availableMemoryMB / $totalMemoryMB)) * 100, 2) } else { $null }
        CommitUsedBytes = $counters['\Memory\Committed Bytes']
        CommitLimitBytes = $counters['\Memory\Commit Limit']
        DiskAverageTransferSeconds = $counters['\PhysicalDisk(_Total)\Avg. Disk sec/Transfer']
        DiskQueueLength = $counters['\PhysicalDisk(_Total)\Current Disk Queue Length']
        CounterErrors = $counters.Error
        RunningServices = @(Get-Service | Where-Object Status -eq 'Running').Count
        RunningProcesses = @(Get-Process).Count
        SystemUptime = ((Get-Date) - $os.LastBootUpTime).ToString()
        LastBoot = Get-WOBootMetric -EventId 100
        LastShutdown = Get-WOBootMetric -EventId 200
        Explorer = Get-WOExplorerBenchmarkMetric
        Trim = $trim
        Gateway = $gateway; GatewayPing = $ping
        DpcLatency = 'Not measured. Use a current DPC/ISR tracing tool such as LatencyMon or Windows Performance Recorder for a workload-specific diagnosis.'
        Hardware = $Context.Hardware
    }
    $directory = Join-Path $Context.RootPath 'Exports'
    $path = Join-Path $directory ("Benchmark-{0}-{1}.json" -f $Label, (Get-Date -Format 'yyyyMMdd-HHmmss'))
    $result | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $path -Encoding UTF8
    Add-WOFinding -Context $Context -Category 'Benchmark' -Message "Benchmark '$Label' written to $path."
    $Context.Benchmark = $result
    return $result
}

function Get-WOBenchmarkDelta {
    [CmdletBinding()]
    param([AllowNull()][object]$Before, [AllowNull()][object]$After)
    if ($null -eq $Before -or $null -eq $After) { return $null }
    if ($Before -isnot [ValueType] -or $After -isnot [ValueType]) { return $null }
    return [math]::Round(([double]$After - [double]$Before), 3)
}

function Compare-WOBenchmark {
    <#
    .SYNOPSIS
    Compares two benchmark JSON files and writes JSON and Markdown delta reports.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidateScript({ Test-Path -LiteralPath $_ -PathType Leaf })][string]$BeforePath, [Parameter(Mandatory)][ValidateScript({ Test-Path -LiteralPath $_ -PathType Leaf })][string]$AfterPath, [Parameter(Mandatory)][string]$OutputDirectory)
    $before = Get-Content -LiteralPath $BeforePath -Raw | ConvertFrom-Json -ErrorAction Stop
    $after = Get-Content -LiteralPath $AfterPath -Raw | ConvertFrom-Json -ErrorAction Stop
    if (-not (Test-Path -LiteralPath $OutputDirectory)) { New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null }
    $metrics = @('CpuIdlePercent', 'MemoryAvailableMB', 'MemoryUsedMB', 'MemoryUsedPercent', 'CommitUsedBytes', 'CommitLimitBytes', 'DiskAverageTransferSeconds', 'DiskQueueLength', 'RunningServices', 'RunningProcesses')
    $deltas = foreach ($metric in $metrics) { [pscustomobject]@{ Metric = $metric; Before = $before.$metric; After = $after.$metric; Delta = Get-WOBenchmarkDelta -Before $before.$metric -After $after.$metric } }
    $comparison = [pscustomobject]@{ GeneratedAtUtc = (Get-Date).ToUniversalTime().ToString('o'); Before = $before; After = $after; Deltas = @($deltas); Notes = @('Compare samples taken under comparable workloads and idle periods.', 'Explorer launch duration is intentionally not measured by restarting Explorer.', 'DPC latency requires workload-specific tracing.') }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $jsonPath = Join-Path $OutputDirectory ("BenchmarkComparison-$stamp.json")
    $comparison | ConvertTo-Json -Depth 14 | Set-Content -LiteralPath $jsonPath -Encoding UTF8
    $markdownPath = Join-Path $OutputDirectory ("BenchmarkComparison-$stamp.md")
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('# Benchmark comparison')
    $lines.Add('')
    $lines.Add('| Metric | Before | After | Delta |')
    $lines.Add('| --- | ---: | ---: | ---: |')
    foreach ($delta in $deltas) { $lines.Add("| $($delta.Metric) | $($delta.Before) | $($delta.After) | $($delta.Delta) |") }
    $lines.Add('')
    foreach ($note in $comparison.Notes) { $lines.Add("- $note") }
    $lines | Set-Content -LiteralPath $markdownPath -Encoding UTF8
    return [pscustomobject]@{ Comparison = $comparison; Json = $jsonPath; Markdown = $markdownPath }
}
