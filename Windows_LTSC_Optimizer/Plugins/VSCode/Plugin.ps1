function Invoke-WOVSCodePlugin {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter(Mandatory)]$Manifest)
    if ($Context.Hardware.Software.VSCode) { Add-WOFinding -Context $Context -Category 'Plugin:VSCode' -Message 'VS Code detected. Use workspace exclusions for generated folders and limit concurrent language servers on an 8 GB host.' }
    else { Add-WOSkip -Context $Context -Target $Manifest.Id -Reason 'Visual Studio Code is not installed.' }
}
