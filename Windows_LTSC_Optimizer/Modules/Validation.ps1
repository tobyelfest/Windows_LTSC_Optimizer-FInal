function Assert-WOPrerequisites {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)

    if (-not (Test-WOAdministrator)) { throw 'Run this script in an elevated PowerShell session (Run as administrator).' }
    $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
    if ($os.Caption -notmatch 'Windows 10|Windows 11') { throw "Unsupported OS: $($os.Caption). This framework supports Windows client only." }
    if ([int]$os.BuildNumber -lt 19041) { throw "Unsupported Windows build $($os.BuildNumber). Windows 10 2004 / build 19041 or later is required." }
    Add-WOFinding -Context $Context -Category 'Validation' -Message "Validated $($os.Caption), build $($os.BuildNumber), with administrator privilege."
}

function Test-WOProfileCompatibility {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter(Mandatory)]$Definition)

    $h = $Context.Hardware
    if ((Test-WOSelectedProfile -Context $Context -Profile 'Development') -and -not $h.HyperV.Enabled -and -not $h.Software.Docker) {
        Add-WOFinding -Context $Context -Category 'Compatibility' -Severity Warn -Message 'Development profile detected neither Docker nor Hyper-V. No virtualization feature will be removed or installed automatically.'
    }
    if ((Test-WOSelectedProfile -Context $Context -Profile 'AI') -and $h.Memory.TotalGB -lt 16) {
        Add-WOFinding -Context $Context -Category 'Compatibility' -Severity Warn -Message 'AI profile: 8 GB-class systems should avoid concurrent local model inference, streaming, and browser-heavy workloads.'
    }
    if (((Test-WOSelectedProfile -Context $Context -Profile 'Gaming') -or (Test-WOSelectedProfile -Context $Context -Profile 'Streaming')) -and -not $h.GPU.Nvidia -and -not $h.GPU.AMD) {
        Add-WOFinding -Context $Context -Category 'Compatibility' -Severity Warn -Message 'No NVIDIA or AMD display adapter was detected; driver-specific guidance will be skipped.'
    }
}
