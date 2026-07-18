function Invoke-WOSteamPlugin {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter(Mandatory)]$Manifest)
    if ($Context.Hardware.Software.Steam) { Add-WOFinding -Context $Context -Category 'Plugin:Steam' -Message 'Steam detected. Schedule downloads, shader pre-caching, and game updates outside benchmark or live-streaming sessions.' }
    else { Add-WOSkip -Context $Context -Target $Manifest.Id -Reason 'Steam is not installed.' }
}
