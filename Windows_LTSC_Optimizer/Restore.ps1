#Requires -Version 5.1
<#
.SYNOPSIS
Restores policy, service, task, and active power-plan state from a framework backup.
#>
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory = $true)]
    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Container })]
    [string]$BackupPath,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$moduleRoot = Join-Path $PSScriptRoot 'Modules'
foreach ($moduleFile in @('Logging.ps1', 'Core.ps1', 'Validation.ps1', 'RestoreModule.ps1', 'Reporting.ps1')) {
    . (Join-Path $moduleRoot $moduleFile)
}

$context = New-WOContext -RootPath $PSScriptRoot -Profile 'Restore' -DryRun:$DryRun -Cmdlet $PSCmdlet
try {
    Assert-WOPrerequisites -Context $context
    Restore-WOBackup -Context $context -BackupPath (Resolve-Path -LiteralPath $BackupPath).Path
    $restoreValidation = Test-WORestoreResult -Context $context -BackupPath (Resolve-Path -LiteralPath $BackupPath).Path
    $context.RestoreValidation = $restoreValidation
    Export-WOExecutionSummary -Context $context | Out-Null
    $reports = New-WOOptimizationReport -Context $context
    Write-WOLog -Context $context -Level Info -Message "Restore completed. Validation passed: $($restoreValidation.Passed). Reports: $($reports.Directory). Restart Windows if the restored policy or service state requires it."
}
catch {
    if ($context) { Add-WOErrorRecord -Context $context -Target 'Restore' -Message $_.Exception.Message }
    throw
}
