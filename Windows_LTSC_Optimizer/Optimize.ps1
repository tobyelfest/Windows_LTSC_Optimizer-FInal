#Requires -Version 5.1
<#
.SYNOPSIS
Applies a conservative, backed-up Windows 10/11 optimization profile.
.DESCRIPTION
Every state-changing action is routed through ShouldProcess, logged, and preceded by a rollback backup.
Use -WhatIf to preview changes and -DryRun for a framework-level non-mutating preview.
#>
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
param(
    [ValidateSet('Balanced', 'Gaming', 'Streaming', 'Development', 'AI')]
    [string[]]$Profile = @('Balanced'),
    [switch]$AutoProfile,
    [switch]$DryRun,
    [switch]$DeferThirdPartyUpdaters,
    [switch]$DisableBluetooth,
    [switch]$DisablePrinting,
    [string[]]$DisableStartupEntry = @(),
    [switch]$RunReTrim,
    [switch]$EnableFastStartup,
    [switch]$UseUltimatePerformance
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$moduleRoot = Join-Path $PSScriptRoot 'Modules'
$moduleFiles = @(
    'Logging.ps1', 'Core.ps1', 'Hardware.ps1', 'Validation.ps1', 'Backup.ps1', 'Dependency.ps1', 'DecisionEngine.ps1', 'Health.ps1', 'Reporting.ps1', 'Plugin.ps1', 'Wizard.ps1',
    'Registry.ps1', 'Privacy.ps1', 'Telemetry.ps1', 'Services.ps1',
    'ScheduledTasks.ps1', 'Startup.ps1', 'WindowsFeatures.ps1', 'Storage.ps1',
    'Memory.ps1', 'Power.ps1', 'Network.ps1', 'Gaming.ps1', 'Streaming.ps1',
    'Development.ps1', 'AI.ps1', 'Explorer.ps1', 'Nvidia.ps1', 'AMD.ps1',
    'Benchmark.ps1'
)

foreach ($moduleFile in $moduleFiles) {
    $path = Join-Path $moduleRoot $moduleFile
    if (-not (Test-Path -LiteralPath $path)) { throw "Required module is missing: $path" }
    . $path
}

$context = New-WOContext -RootPath $PSScriptRoot -Profile ($Profile -join '+') -DryRun:$DryRun -Cmdlet $PSCmdlet
try {
    Write-WOLog -Context $context -Level Info -Message "Starting requested profile set '$($Profile -join '+')'."
    Assert-WOPrerequisites -Context $context
    $context.Hardware = Get-WOHardwareInventory -Context $context
    $userConfiguration = Get-WOUserConfiguration -RootPath $PSScriptRoot
    $definitions = @($Profile | ForEach-Object { Get-WOProfileDefinition -RootPath $PSScriptRoot -Profile $_ })
    $context.Dependencies = Get-WODependencyAnalysis -Context $context -UserConfiguration $userConfiguration
    $context.Health = Get-WOSystemHealth -Context $context
    $overrides = @{ DeferThirdPartyUpdaters = [bool]$DeferThirdPartyUpdaters; DisableBluetooth = [bool]$DisableBluetooth; DisablePrinting = [bool]$DisablePrinting; RunReTrim = [bool]$RunReTrim; EnableFastStartup = [bool]$EnableFastStartup }
    if ($UseUltimatePerformance) { $overrides.PowerPlan = 'UltimatePerformance' }
    $context.Decision = Get-WODecisionPlan -Context $context -Definitions $definitions -RequestedProfiles $Profile -Overrides $overrides -AutoProfile:$AutoProfile
    $context.SelectedProfiles = @($context.Decision.SelectedProfiles)
    $context.Profile = $context.Decision.EffectiveProfile.Profile
    $context.ProfileDefinition = $context.Decision.EffectiveProfile
    Test-WOProfileCompatibility -Context $context -Definition $context.ProfileDefinition
    Add-WOFinding -Context $context -Category 'Decision' -Message "Recommended profile set: $($context.Decision.RecommendedProfiles -join '+'); selected: $($context.SelectedProfiles -join '+')."
    foreach ($guardrail in $context.Decision.Guardrails) { Add-WOFinding -Context $context -Category 'Decision' -Severity Warn -Message $guardrail }

    if (-not $DryRun -and -not $WhatIfPreference) { $backupPath = New-WOBackup -Context $context; Test-WOBackupIntegrity -Context $context -BackupPath $backupPath | Out-Null }
    else { Write-WOLog -Context $context -Level Info -Message 'Dry-run/WhatIf selected; no backup or configuration change will be made.' }

    foreach ($startupIdentifier in $DisableStartupEntry) {
        if ($startupIdentifier -notmatch '^(HKCU|HKLM)\|(.+)$') { throw "Invalid startup identifier '$startupIdentifier'. Use HKCU|ValueName or HKLM|ValueName." }
        Disable-WOStartupEntry -Context $context -Scope $Matches[1] -Name $Matches[2]
    }

    Invoke-WORegistryPolicies -Context $context
    Invoke-WOPrivacyConfiguration -Context $context
    Invoke-WOTelemetryConfiguration -Context $context
    Invoke-WOServiceConfiguration -Context $context
    Invoke-WOScheduledTaskConfiguration -Context $context
    Invoke-WOStartupAudit -Context $context
    Invoke-WOWindowsFeatureAudit -Context $context
    Invoke-WOStorageConfiguration -Context $context
    Invoke-WOMemoryAssessment -Context $context
    Invoke-WOPowerConfiguration -Context $context
    Invoke-WONetworkAssessment -Context $context
    Invoke-WOGamingConfiguration -Context $context
    Invoke-WOStreamingAssessment -Context $context
    Invoke-WODevelopmentAssessment -Context $context
    Invoke-WOAIAssessment -Context $context
    Invoke-WOExplorerAssessment -Context $context
    Invoke-WONvidiaAssessment -Context $context
    Invoke-WOAMDAssessment -Context $context
    Invoke-WOPlugins -Context $context
    Export-WOExecutionSummary -Context $context | Out-Null
    $reports = New-WOOptimizationReport -Context $context

    Write-WOLog -Context $context -Level Info -Message "Completed profile '$($context.Profile)'. Review $($context.LogPath), $($context.ExportPath), and $($reports.Directory)."
}
catch {
    if ($context) { Add-WOErrorRecord -Context $context -Target 'Optimize' -Message $_.Exception.Message }
    throw
}
