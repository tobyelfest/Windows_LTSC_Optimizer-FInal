function Invoke-WONvidiaAssessment {
    <#
    .SYNOPSIS
    Detects NVIDIA hardware and records manual, driver-supported recommendations.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)

    if (-not $Context.Hardware.GPU.Nvidia) { return }
    $adapters = @($Context.Hardware.GPU.Adapters | Where-Object { $_.Name -match 'NVIDIA' })
    Add-WOFinding -Context $Context -Category 'NVIDIA' -Message ("Detected NVIDIA adapter(s): " + (($adapters | ForEach-Object { "$($_.Name) (driver $($_.DriverVersion))" }) -join '; '))
    Add-WOFinding -Context $Context -Category 'NVIDIA' -Message 'Set Power management mode, Low Latency/Reflex behavior, shader cache, and per-game V-Sync in NVIDIA Control Panel or the game. These are not forced via private driver registry/profile formats.'
    Add-WOFinding -Context $Context -Category 'NVIDIA' -Message 'Resizable BAR is firmware/platform dependent. Verify it in NVIDIA System Information; this framework does not alter BIOS, Secure Boot, or PCIe firmware settings.'
}
