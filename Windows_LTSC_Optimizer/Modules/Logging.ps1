function Start-WOLog {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)

    $logDirectory = Join-Path $Context.RootPath 'Logs'
    if (-not (Test-Path -LiteralPath $logDirectory)) { New-Item -ItemType Directory -Path $logDirectory -Force | Out-Null }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $Context.LogPath = Join-Path $logDirectory ("{0}-{1}.log" -f $Context.Action, $stamp)
    New-Item -ItemType File -Path $Context.LogPath -Force | Out-Null
    Write-WOLog -Context $Context -Level Info -Message "Windows LTSC Optimizer started. Action=$($Context.Action); Profile=$($Context.Profile); DryRun=$($Context.DryRun)."
}

function Write-WOLog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Context,
        [Parameter(Mandatory)][ValidateSet('Debug', 'Info', 'Warn', 'Error')][string]$Level,
        [Parameter(Mandatory)][string]$Message
    )

    $line = '{0:u} [{1}] {2}' -f (Get-Date), $Level.ToUpperInvariant(), $Message
    if ($Context.LogPath) { Add-Content -LiteralPath $Context.LogPath -Value $line -Encoding UTF8 }
    # The caller decides whether an error is terminating. Logging must never mask the original exception.
    if ($Level -eq 'Warn') { Write-Warning $line } else { Write-Verbose $line }
}

function Export-WOExecutionSummary {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)

    $exportDirectory = Join-Path $Context.RootPath 'Exports'
    if (-not (Test-Path -LiteralPath $exportDirectory)) { New-Item -ItemType Directory -Path $exportDirectory -Force | Out-Null }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $Context.ExportPath = Join-Path $exportDirectory ("{0}-{1}.json" -f $Context.Action, $stamp)
    [pscustomobject]@{
        FrameworkVersion = '1.0.0'
        Timestamp        = (Get-Date).ToUniversalTime().ToString('o')
        Action           = $Context.Action
        Profile          = $Context.Profile
        SelectedProfiles = @($Context.SelectedProfiles)
        DryRun           = $Context.DryRun
        StartedAtUtc     = $Context.StartedAtUtc.ToString('o')
        Duration         = Get-WOElapsedDuration -Context $Context
        BackupPath       = $Context.BackupPath
        Changes          = @($Context.Changes)
        Skipped          = @($Context.Skipped)
        Findings         = @($Context.Findings)
        Errors           = @($Context.Errors)
        Hardware         = $Context.Hardware
        Decision         = $Context.Decision
        Dependencies     = $Context.Dependencies
        Health           = $Context.Health
        Benchmark        = $Context.Benchmark
    } | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $Context.ExportPath -Encoding UTF8
    return $Context.ExportPath
}
