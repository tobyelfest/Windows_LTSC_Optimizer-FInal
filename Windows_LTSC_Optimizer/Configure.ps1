#Requires -Version 5.1
<#
.SYNOPSIS
Runs the first-run workload configuration wizard for Windows LTSC Optimizer.
#>
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Low')]
param([switch]$NonInteractive)

$ErrorActionPreference = 'Stop'
$moduleRoot = Join-Path $PSScriptRoot 'Modules'
foreach ($moduleFile in @('Logging.ps1', 'Core.ps1', 'Hardware.ps1', 'DecisionEngine.ps1', 'Wizard.ps1')) { . (Join-Path $moduleRoot $moduleFile) }
$context = New-WOContext -RootPath $PSScriptRoot -Profile 'Configure' -DryRun:$false -Cmdlet $PSCmdlet
try {
    $context.Hardware = Get-WOHardwareInventory -Context $context
    Start-WOConfigurationWizard -Context $context -NonInteractive:$NonInteractive | ConvertTo-Json -Depth 5
    Export-WOExecutionSummary -Context $context | Out-Null
}
catch {
    if ($context) { Add-WOErrorRecord -Context $context -Target 'Configure' -Message $_.Exception.Message }
    throw
}
