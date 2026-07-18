function Invoke-WOPrivacyConfiguration {
    <#
    .SYNOPSIS
    Applies conservative, policy-backed privacy settings.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)

    if (-not (Get-WOProfileOption -Context $Context -Name 'PrivacyPolicies')) {
        Add-WOFinding -Context $Context -Category 'Privacy' -Message 'Profile does not request privacy policies.'
        return
    }
    Set-WORegistryDword -Context $Context -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AdvertisingInfo' -Name 'DisabledByGroupPolicy' -Value 1
    Set-WORegistryDword -Context $Context -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' -Name 'DisableTailoredExperiencesWithDiagnosticData' -Value 1
    Set-WORegistryDword -Context $Context -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search' -Name 'AllowCortana' -Value 0
    Set-WORegistryDword -Context $Context -Path 'HKCU:\Software\Policies\Microsoft\Windows\Explorer' -Name 'DisableSearchBoxSuggestions' -Value 1
    Add-WOFinding -Context $Context -Category 'Privacy' -Message 'Advertising ID, tailored diagnostic experiences, Cortana, and web search suggestions are policy-disabled. Local Start/Search remains available.'
}
