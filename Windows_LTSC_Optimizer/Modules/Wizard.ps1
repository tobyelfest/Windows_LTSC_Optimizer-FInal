function Get-WOUserConfiguration {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$RootPath)
    $path = Join-Path (Join-Path $RootPath 'Profiles') 'UserConfiguration.json'
    if (-not (Test-Path -LiteralPath $path)) { return $null }
    try { return (Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -ErrorAction Stop) } catch { return $null }
}

function Read-WOWizardBoolean {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Question, [bool]$Default)
    $defaultText = if ($Default) { 'Y/n' } else { 'y/N' }
    while ($true) {
        $response = (Read-Host "$Question [$defaultText]").Trim()
        if ([string]::IsNullOrWhiteSpace($response)) { return $Default }
        if ($response -match '^(?i)y|yes$') { return $true }
        if ($response -match '^(?i)n|no$') { return $false }
        Write-Warning 'Please enter Y or N.'
    }
}

function Start-WOConfigurationWizard {
    <#
    .SYNOPSIS
    Captures explicit workload requirements for the dependency and decision engines.
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Low')]
    param([Parameter(Mandatory)][hashtable]$Context, [switch]$NonInteractive)

    $hardware = $Context.Hardware
    $questions = @(
        @{ Name = 'UseBluetooth'; Prompt = 'Do you use Bluetooth devices?'; Default = [bool]$hardware.Devices.Bluetooth },
        @{ Name = 'UsePrinter'; Prompt = 'Do you use a physical printer?'; Default = [bool]$hardware.Devices.Printer },
        @{ Name = 'UseDocker'; Prompt = 'Do you use Docker?'; Default = [bool]$hardware.Software.Docker },
        @{ Name = 'UseHyperV'; Prompt = 'Do you use Hyper-V or WSL virtualization?'; Default = [bool]($hardware.HyperV.Enabled -or $hardware.Software.WSL) },
        @{ Name = 'UseMySQL'; Prompt = 'Do you use MySQL locally?'; Default = [bool]$hardware.Software.MySQL },
        @{ Name = 'UseOBS'; Prompt = 'Do you use OBS or streaming software?'; Default = [bool]($hardware.Software.OBS -or $hardware.Software.TikTokLiveStudio) },
        @{ Name = 'UseOllama'; Prompt = 'Do you use Ollama or local AI inference?'; Default = [bool]$hardware.Software.Ollama }
    )
    $configuration = [ordered]@{ Version = '1.0'; CreatedAtUtc = (Get-Date).ToUniversalTime().ToString('o') }
    foreach ($question in $questions) { $configuration[$question.Name] = if ($NonInteractive) { $question.Default } else { Read-WOWizardBoolean -Question $question.Prompt -Default $question.Default } }
    $configuration.RecommendedProfiles = Get-WORecommendedProfiles -Context $Context
    $path = Join-Path (Join-Path $Context.RootPath 'Profiles') 'UserConfiguration.json'
    if ($PSCmdlet.ShouldProcess($path, 'Write workload configuration')) {
        [pscustomobject]$configuration | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $path -Encoding UTF8
        Add-WOFinding -Context $Context -Category 'Wizard' -Message "Saved workload configuration to $path."
    }
    return [pscustomobject]$configuration
}
