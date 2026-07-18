function Invoke-WOExplorerAssessment {
    <#
    .SYNOPSIS
    Records Explorer-related guidance without forcing shutdown timeout or menu-delay registry values.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)

    $quickAccess = Get-WORegistryValue -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'LaunchTo'
    Add-WOFinding -Context $Context -Category 'Explorer' -Message "Explorer LaunchTo value: $quickAccess. Explorer timeout and MenuShowDelay registry values are intentionally not changed; they can trade data integrity and responsiveness for cosmetic benchmark gains."
    Add-WOFinding -Context $Context -Category 'Explorer' -Message 'If Explorer is slow, audit shell extensions, cloud-sync overlays, and network locations first; these are common real causes and should be handled per application.'
}
