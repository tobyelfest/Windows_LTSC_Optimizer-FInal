function Get-WOProtectedServiceName {
    [CmdletBinding()]
    param()
    return @('RpcSs', 'PlugPlay', 'Dhcp', 'Dnscache', 'Audiosrv', 'EventLog', 'Winmgmt', 'WinDefend', 'Schedule', 'COMSysApp', 'DcomLaunch', 'LSM', 'CryptSvc', 'wuauserv', 'BITS', 'NlaSvc', 'nsi', 'Wcmsvc')
}

function Disable-WOServiceSafely {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][string]$Reason)

    if ($Name -in (Get-WOProtectedServiceName)) {
        Add-WOFinding -Context $Context -Category 'Services' -Severity Warn -Message "Protected service '$Name' was refused."
        return
    }
    if ((Test-WOCommand -Name Test-WODependencyProtectedService) -and (Test-WODependencyProtectedService -Context $Context -Name $Name)) {
        Add-WOSkip -Context $Context -Target $Name -Reason 'A detected application, device, or user preference depends on this service.'
        return
    }
    $service = Get-CimInstance Win32_Service -Filter "Name='$Name'" -ErrorAction SilentlyContinue
    if (-not $service) { Write-WOLog -Context $Context -Level Debug -Message "Service not installed: $Name"; return }
    if ($service.StartMode -eq 'Disabled') { return }
    Invoke-WOAction -Context $Context -Target "$Name ($($service.DisplayName))" -Operation "Disable nonessential service: $Reason" -PreviousValue $service.StartMode -NewValue 'Disabled' -ScriptBlock {
        Set-Service -Name $Name -StartupType Disabled -ErrorAction Stop
    } | Out-Null
}

function Invoke-WOServiceConfiguration {
    <#
    .SYNOPSIS
    Defers only an explicit allow-list of optional consumer services; it never stops active processes.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)

    foreach ($service in @('Fax', 'MapsBroker', 'RetailDemo', 'XblAuthManager', 'XblGameSave', 'XboxNetApiSvc', 'XboxGipSvc')) {
        Disable-WOServiceSafely -Context $Context -Name $service -Reason 'optional consumer capability'
    }
    if (Get-WOProfileOption -Context $Context -Name 'DisableBluetooth') {
        Disable-WOServiceSafely -Context $Context -Name 'bthserv' -Reason 'Bluetooth explicitly disabled by caller'
    }
    if (Get-WOProfileOption -Context $Context -Name 'DisablePrinting') {
        Disable-WOServiceSafely -Context $Context -Name 'Spooler' -Reason 'printing explicitly disabled by caller'
    }
    if (Get-WOProfileOption -Context $Context -Name 'DeferThirdPartyUpdaters') {
        foreach ($service in @('gupdate', 'gupdatem', 'GoogleUpdaterInternalService', 'GoogleUpdaterService', 'EpicOnlineServices', 'DiscordUpdate', 'NahimicService')) {
            Disable-WOServiceSafely -Context $Context -Name $service -Reason 'explicitly requested third-party updater deferral'
        }
        Add-WOFinding -Context $Context -Category 'Services' -Severity Warn -Message 'Third-party updater deferral can delay security and product updates. Re-enable it after maintenance.'
    }
    if (Test-WOSelectedProfile -Context $Context -Profile 'Development') {
        Add-WOFinding -Context $Context -Category 'Services' -Message 'Development profile protects Docker, Hyper-V, WSL, and MySQL; none are service-disable candidates.'
    }
    if (Test-WOSelectedProfile -Context $Context -Profile 'AI') {
        Add-WOFinding -Context $Context -Category 'Services' -Message 'AI profile does not disable Ollama or related local-inference services.'
    }
}
