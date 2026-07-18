function Invoke-WODevelopmentAssessment {
    <#
    .SYNOPSIS
    Preserves development dependencies and reports capacity constraints.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)

    if (-not (Test-WOSelectedProfile -Context $Context -Profile 'Development')) { return }
    $s = $Context.Hardware.Software
    Add-WOFinding -Context $Context -Category 'Development' -Message "Docker=$($s.Docker); WSL=$($s.WSL); MySQL=$($s.MySQL); Node.js=$($s.NodeJS); Python=$($s.Python); VS Code=$($s.VSCode). None is disabled by this profile."
    Add-WOFinding -Context $Context -Category 'Development' -Message 'For an 8 GB host, configure Docker Desktop resource limits and stop unused containers. Prefer one heavy workload at a time (Docker build, database, local AI model, or game/stream).'
}
