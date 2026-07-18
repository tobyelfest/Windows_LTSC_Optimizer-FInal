function Invoke-WODockerPlugin {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter(Mandatory)]$Manifest)
    if ($Context.Hardware.Software.Docker) { Add-WOFinding -Context $Context -Category 'Plugin:Docker' -Message 'Docker Desktop detected. Keep virtualization services protected and set Docker resource limits appropriate for the 8 GB host.' }
    else { Add-WOSkip -Context $Context -Target $Manifest.Id -Reason 'Docker Desktop is not installed.' }
}
