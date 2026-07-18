function Invoke-WOWindowsFeatureAudit {
    <#
    .SYNOPSIS
    Audits relevant optional features without removing Windows components.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)
    if (-not (Test-WOCommand -Name Get-WindowsOptionalFeature)) { Add-WOFinding -Context $Context -Category 'Features' -Message 'Optional-feature cmdlets are unavailable; feature audit skipped.'; return }
    $names = @('Microsoft-Hyper-V-All', 'VirtualMachinePlatform', 'Microsoft-Windows-Subsystem-Linux', 'WorkFolders-Client', 'Printing-PrintToPDFServices-Features')
    $features = foreach ($name in $names) { Get-WindowsOptionalFeature -Online -FeatureName $name -ErrorAction SilentlyContinue }
    $enabled = @($features | Where-Object { $_ -and $_.State -eq 'Enabled' } | Select-Object -ExpandProperty FeatureName)
    $enabledText = if ($enabled.Count -gt 0) { $enabled -join ', ' } else { 'none' }
    Add-WOFinding -Context $Context -Category 'Features' -Message ("Enabled relevant optional features: {0}. No Windows feature is removed automatically." -f $enabledText)
}
