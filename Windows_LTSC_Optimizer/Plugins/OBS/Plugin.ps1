function Invoke-WOOBSPlugin {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter(Mandatory)]$Manifest)
    if ($Context.Hardware.Software.OBS) { Add-WOFinding -Context $Context -Category 'Plugin:OBS' -Message 'OBS detected. Validate encoder load and dropped frames from OBS Stats during a representative streaming session.' }
    else { Add-WOSkip -Context $Context -Target $Manifest.Id -Reason 'OBS Studio is not installed.' }
}
