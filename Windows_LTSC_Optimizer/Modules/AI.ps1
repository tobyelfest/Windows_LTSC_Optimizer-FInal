function Invoke-WOAIAssessment {
    <#
    .SYNOPSIS
    Preserves local AI software and provides evidence-based capacity guidance.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)

    if (-not (Test-WOSelectedProfile -Context $Context -Profile 'AI')) { return }
    $s = $Context.Hardware.Software
    Add-WOFinding -Context $Context -Category 'AI' -Message "Ollama=$($s.Ollama); Claude Desktop=$($s.Claude). Local AI services are not disabled and no unsupported memory allocation is forced."
    Add-WOFinding -Context $Context -Category 'AI' -Severity Warn -Message '8 GB RAM and a 4 GB GPU are capacity limits, not a Windows tuning problem. Use small, quantized models; keep the system-managed pagefile; close Docker/OBS/browser-heavy workloads during inference.'
}
