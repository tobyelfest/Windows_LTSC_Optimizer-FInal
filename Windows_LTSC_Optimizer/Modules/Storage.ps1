function Test-WONvmePresent {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)
    try {
        $physical = Get-PhysicalDisk -ErrorAction Stop
        return [bool]($physical | Where-Object { $_.BusType -eq 'NVMe' })
    }
    catch { return [bool]($Context.Hardware.Storage.Disks | Where-Object { $_.Model -match 'NVMe|Legend' }) }
}

function Invoke-WOStorageConfiguration {
    <#
    .SYNOPSIS
    Verifies TRIM and optionally issues a supported ReTrim operation on NVMe storage.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)

    $nvme = Test-WONvmePresent -Context $Context
    if (-not $nvme) { Add-WOFinding -Context $Context -Category 'Storage' -Message 'No NVMe device detected; NVMe-specific actions skipped.'; return }
    $trim = (& fsutil.exe behavior query DisableDeleteNotify 2>&1 | Out-String)
    Add-WOFinding -Context $Context -Category 'Storage' -Message ("TRIM query: " + ($trim -replace "[\r\n]+", '; ').Trim())
    if ($trim -match 'NTFS\s+DisableDeleteNotify\s+=\s+1' -and (Get-WOProfileOption -Context $Context -Name 'EnsureTrim' $true)) {
        Invoke-WOExternalCommand -Context $Context -FilePath 'fsutil.exe' -Arguments @('behavior', 'set', 'DisableDeleteNotify', '0') -Description 'Enable NTFS TRIM notification'
    }
    if (Get-WOProfileOption -Context $Context -Name 'RunReTrim') {
        if (Test-WOCommand -Name Optimize-Volume) {
            Invoke-WOAction -Context $Context -Target 'C:' -Operation 'Issue supported NVMe ReTrim' -ScriptBlock { Optimize-Volume -DriveLetter C -ReTrim -ErrorAction Stop | Out-Null } | Out-Null
        }
    }
    Add-WOFinding -Context $Context -Category 'Storage' -Message 'Search indexing is not disabled automatically. On an 8 GB computer, exclude only known large, non-searchable project/build folders through Windows indexing options.'
}
