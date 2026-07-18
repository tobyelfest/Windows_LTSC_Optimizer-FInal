function Invoke-WODiscordPlugin {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter(Mandatory)]$Manifest)
    if ($Context.Hardware.Software.Discord) { Add-WOFinding -Context $Context -Category 'Plugin:Discord' -Message 'Discord detected. Keep its updater active unless third-party updater deferral is explicitly requested and followed by scheduled maintenance.' }
    else { Add-WOSkip -Context $Context -Target $Manifest.Id -Reason 'Discord is not installed.' }
}
