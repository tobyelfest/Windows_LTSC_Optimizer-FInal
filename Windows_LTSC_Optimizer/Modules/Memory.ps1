function Invoke-WOMemoryAssessment {
    <#
    .SYNOPSIS
    Assesses commit pressure and reports a safe pagefile recommendation without changing memory-manager settings.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)
    $os = Get-CimInstance Win32_OperatingSystem
    $computer = Get-CimInstance Win32_ComputerSystem
    $totalMB = [math]::Round($computer.TotalPhysicalMemory / 1MB)
    $availableMB = [math]::Round($os.FreePhysicalMemory / 1KB)
    $commitUsedMB = [math]::Round(($os.TotalVirtualMemorySize - $os.FreeVirtualMemory) / 1KB)
    $compression = if (Test-WOCommand -Name Get-MMAgent) { (Get-MMAgent).MemoryCompression } else { $null }
    Add-WOFinding -Context $Context -Category 'Memory' -Message "RAM total: $totalMB MB; currently available: $availableMB MB; virtual-memory usage: $commitUsedMB MB; memory compression: $compression."
    if ($totalMB -le 8192) {
        Add-WOFinding -Context $Context -Category 'Memory' -Severity Warn -Message '8 GB RAM detected. Keep a system-managed pagefile and Memory Compression enabled; reduce concurrent browsers, local AI models, Docker workloads, and game/streaming overlap before considering service changes.'
    }
    elseif (-not $computer.AutomaticManagedPagefile) {
        Add-WOFinding -Context $Context -Category 'Memory' -Severity Warn -Message 'A manually managed pagefile is configured. Verify it has adequate free disk space and commit headroom; this framework never disables or shrinks the pagefile.'
    }
}
