function Invoke-WONetworkAssessment {
    <#
    .SYNOPSIS
    Audits supported TCP and Receive Side Scaling state without applying latency folklore.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)

    if (-not (Test-WOCommand -Name Get-NetAdapter)) {
        Add-WOFinding -Context $Context -Category 'Network' -Severity Warn -Message 'NetAdapter cmdlets are unavailable; network audit skipped without changing settings.'
        return
    }
    $adapters = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object Status -eq 'Up')
    if (-not $adapters) { Add-WOFinding -Context $Context -Category 'Network' -Severity Warn -Message 'No active physical network adapter was detected.'; return }
    foreach ($adapter in $adapters) {
        $rss = if (Test-WOCommand -Name Get-NetAdapterRss) { Get-NetAdapterRss -Name $adapter.Name -ErrorAction SilentlyContinue } else { $null }
        $rssText = if ($rss) { "RSS Enabled=$($rss.Enabled), Queues=$($rss.NumberOfReceiveQueues)" } else { 'RSS state unavailable' }
        Add-WOFinding -Context $Context -Category 'Network' -Message "$($adapter.Name): link $($adapter.LinkSpeed); $rssText."
    }
    $tcp = (& netsh.exe interface tcp show global 2>&1 | Out-String).Trim()
    Add-WOFinding -Context $Context -Category 'Network' -Message ("TCP global settings: " + ($tcp -replace "[\r\n]+", '; '))
    Add-WOFinding -Context $Context -Category 'Network' -Message 'TCP auto-tuning, RSS, QoS, and the NIC driver are left at supported driver/Windows defaults. NetworkThrottlingIndex and undocumented NIC registry values are not performance controls in this framework.'
}
