function Invoke-WOOllamaPlugin {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter(Mandatory)]$Manifest)
    if ($Context.Hardware.Software.Ollama) { Add-WOFinding -Context $Context -Category 'Plugin:Ollama' -Message 'Ollama detected. Use a small quantized model and avoid concurrent Docker/streaming workloads on an 8 GB system.' }
    else { Add-WOSkip -Context $Context -Target $Manifest.Id -Reason 'Ollama is not installed.' }
}
