function Invoke-WORegistryPolicies {
    <#
    .SYNOPSIS
    Applies only Windows policy-backed registry settings used by the selected profile.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)

    if (Get-WOProfileOption -Context $Context -Name 'DisableGameDVR') {
        Set-WORegistryDword -Context $Context -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR' -Name 'AllowGameDVR' -Value 0
        Add-WOFinding -Context $Context -Category 'Registry' -Message 'Windows Game Recording and Broadcasting is disabled through its supported policy. Game Bar capture will be unavailable.'
    }
    Set-WORegistryDword -Context $Context -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' -Name 'DisableWindowsConsumerFeatures' -Value 1
    Set-WORegistryDword -Context $Context -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' -Name 'EnableActivityFeed' -Value 0
    Set-WORegistryDword -Context $Context -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' -Name 'PublishUserActivities' -Value 0
    Set-WORegistryDword -Context $Context -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' -Name 'UploadUserActivities' -Value 0
    Add-WOFinding -Context $Context -Category 'Registry' -Message 'MenuShowDelay, AutoEndTasks, HungAppTimeout, WaitToKillServiceTimeout, MMCSS, NetworkThrottlingIndex, MPO, HAGS, and NTFS “tweak” values are intentionally not changed: they are not safe, supported performance controls for this framework.'
}
