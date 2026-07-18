function Invoke-WOGamingConfiguration {
    <#
    .SYNOPSIS
    Provides gameplay-safe configuration findings after the Game DVR policy is handled centrally.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)

    if (-not (Test-WOSelectedProfile -Context $Context -Profile 'Gaming') -and -not (Test-WOSelectedProfile -Context $Context -Profile 'Streaming')) { return }
    $refresh = @($Context.Hardware.Monitor | Where-Object { $_.RefreshRate -gt 0 } | Select-Object -ExpandProperty RefreshRate)
    $refreshText = if ($refresh) { $refresh -join ', ' } else { 'not reported by WMI' }
    Add-WOFinding -Context $Context -Category 'Gaming' -Message "Reported monitor refresh rate(s): $refreshText Hz. Verify the desired 240 Hz mode in Windows Settings and NVIDIA Control Panel."
    Add-WOFinding -Context $Context -Category 'Gaming' -Message 'Game Mode, fullscreen-optimization behavior, HAGS, V-Sync, Reflex/Low Latency Mode, and mouse/keyboard polling are driver- or game-dependent. The framework does not force their undocumented registry values.'
    Add-WOFinding -Context $Context -Category 'Gaming' -Message 'For consistent input latency, use a stable GPU driver, avoid USB hubs for 1000 Hz devices, and test each game’s frame limiter/V-Sync combination instead of applying global latency tweaks.'
}
