#Requires -Version 5.1
# Requires -Modules Pester

<#+
.SYNOPSIS
Non-mutating smoke tests for the Windows LTSC Optimizer project structure and safety contracts.
#>

$projectRoot = Split-Path -Parent $PSScriptRoot
$moduleRoot = Join-Path $projectRoot 'Modules'
$moduleFiles = @(
    'Logging.ps1', 'Core.ps1', 'Hardware.ps1', 'Validation.ps1', 'Backup.ps1',
    'Registry.ps1', 'Privacy.ps1', 'Telemetry.ps1', 'Services.ps1',
    'ScheduledTasks.ps1', 'Startup.ps1', 'WindowsFeatures.ps1', 'Storage.ps1',
    'Memory.ps1', 'Power.ps1', 'Network.ps1', 'Gaming.ps1', 'Streaming.ps1',
    'Development.ps1', 'AI.ps1', 'Explorer.ps1', 'Nvidia.ps1', 'AMD.ps1',
    'Benchmark.ps1', 'RestoreModule.ps1'
)

Describe 'Windows LTSC Optimizer safety contract' {
    It 'contains every required module and entry point' {
        foreach ($file in $moduleFiles) { Test-Path -LiteralPath (Join-Path $moduleRoot $file) | Should Be $true }
        foreach ($file in @('Optimize.ps1', 'Restore.ps1', 'Benchmark.ps1', 'README.md', 'LICENSE')) { Test-Path -LiteralPath (Join-Path $projectRoot $file) | Should Be $true }
    }

    It 'has syntactically valid PowerShell source' {
        $errors = @()
        Get-ChildItem -LiteralPath $projectRoot -Recurse -Filter '*.ps1' | ForEach-Object {
            $tokens = $null
            $parseErrors = $null
            [System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$tokens, [ref]$parseErrors) | Out-Null
            $errors += $parseErrors
        }
        $errors | Should BeNullOrEmpty
    }

    It 'loads all modules without executing an optimization' {
        foreach ($file in $moduleFiles) { . (Join-Path $moduleRoot $file) }
        foreach ($functionName in @('New-WOContext', 'New-WOBackup', 'Restore-WOBackup', 'Invoke-WOServiceConfiguration', 'Measure-WOBenchmark')) {
            Get-Command -Name $functionName -ErrorAction SilentlyContinue | Should Not BeNullOrEmpty
        }
    }

    It 'hard-protects Windows core services from the service allow-list' {
        . (Join-Path $moduleRoot 'Services.ps1')
        foreach ($name in @('RpcSs', 'PlugPlay', 'Dhcp', 'Dnscache', 'Audiosrv', 'EventLog', 'Winmgmt', 'WinDefend', 'Schedule', 'CryptSvc', 'wuauserv', 'BITS')) {
            if ((Get-WOProtectedServiceName) -notcontains $name) { throw "Protected service is missing from the deny-list: $name" }
        }
    }

    It 'has complete and conservative profile definitions' {
        foreach ($profile in @('Balanced', 'Gaming', 'Streaming', 'Development', 'AI')) {
            $definition = Get-Content -LiteralPath (Join-Path $projectRoot ("Profiles\\$profile.json")) -Raw | ConvertFrom-Json
            $definition.Profile | Should Be $profile
            foreach ($option in @('DisableGameDVR', 'PrivacyPolicies', 'TelemetryPolicy', 'DeferThirdPartyUpdaters', 'EnsureTrim', 'PowerPlan')) {
                if ($definition.Options.PSObject.Properties.Name -notcontains $option) { throw "Profile $profile is missing option $option" }
            }
            $definition.Options.DeferThirdPartyUpdaters | Should Be $false
        }
    }
}
