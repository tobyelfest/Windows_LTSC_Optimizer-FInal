function Invoke-WOTelemetryConfiguration {
    <#
    .SYNOPSIS
    Sets the minimum diagnostic-data policy only on an edition that supports it.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)

    if (-not (Get-WOProfileOption -Context $Context -Name 'TelemetryPolicy')) { return }
    $caption = $Context.Hardware.OperatingSystem.Caption
    if ($caption -match 'Enterprise|Education') {
        Set-WORegistryDword -Context $Context -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' -Name 'AllowTelemetry' -Value 0
        Set-WORegistryDword -Context $Context -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' -Name 'DoNotShowFeedbackNotifications' -Value 1
        Add-WOFinding -Context $Context -Category 'Telemetry' -Message 'Enterprise/Education diagnostic-data policy is set to the documented Security level. Windows Update, Defender, Event Log, and BITS remain enabled.'
    }
    else {
        Add-WOFinding -Context $Context -Category 'Telemetry' -Severity Warn -Message 'Security diagnostic-data level is limited to Enterprise/Education. No unsupported value was written on this edition.'
    }
}
