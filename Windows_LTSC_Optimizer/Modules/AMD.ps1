function Invoke-WOAMDAssessment {
    <#
    .SYNOPSIS
    Records AMD platform guidance without modifying chipset drivers or firmware.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)

    $cpu = ($Context.Hardware.CPU.Processors | ForEach-Object Name) -join '; '
    if ($cpu -match 'AMD|Ryzen' -or $Context.Hardware.GPU.AMD) {
        Add-WOFinding -Context $Context -Category 'AMD' -Message 'AMD platform detected. Retain current WHQL AMD chipset drivers and UEFI firmware; this framework does not write chipset registry values or alter Precision Boost/BIOS settings.'
    }
}
