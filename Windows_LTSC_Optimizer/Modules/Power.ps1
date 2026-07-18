function Invoke-WOPowerConfiguration {
    <#
    .SYNOPSIS
    Selects an existing, supported Windows power scheme; it never edits BCD or hidden power values.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)
    $requested = [string](Get-WOProfileOption -Context $Context -Name 'PowerPlan' 'Balanced')
    $schemes = (& powercfg.exe /list 2>&1 | Out-String)
    $guid = switch ($requested) {
        'HighPerformance' { '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c' }
        'UltimatePerformance' { 'e9a42b02-d5df-448d-aa00-03f14749eb61' }
        default { '381b4222-f694-41f0-9685-ff5bb260df2e' }
    }
    if ($schemes -notmatch [regex]::Escape($guid)) {
        Add-WOFinding -Context $Context -Category 'Power' -Severity Warn -Message "Requested $requested scheme is unavailable. Existing scheme is retained; no scheme is duplicated automatically."
        return
    }
    Invoke-WOExternalCommand -Context $Context -FilePath 'powercfg.exe' -Arguments @('/setactive', $guid) -Description "Activate $requested power scheme"
    if (Get-WOProfileOption -Context $Context -Name 'EnableFastStartup') {
        Invoke-WOExternalCommand -Context $Context -FilePath 'powercfg.exe' -Arguments @('/hibernate', '/type', 'reduced') -Description 'Configure reduced hiberfile for Fast Startup support'
        Add-WOFinding -Context $Context -Category 'Power' -Message 'Reduced hiberfile supports Fast Startup but not full hibernation. Enable Fast Startup in Control Panel only if its shutdown trade-offs suit this computer.'
    }
    else {
        Add-WOFinding -Context $Context -Category 'Power' -Message 'Fast Startup and hibernation are retained; the framework does not force either setting.'
    }
}
