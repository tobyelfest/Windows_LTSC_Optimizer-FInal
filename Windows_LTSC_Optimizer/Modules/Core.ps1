function New-WOContext {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$RootPath,
        [Parameter(Mandatory)][string]$Profile,
        [switch]$DryRun,
        [System.Management.Automation.PSCmdlet]$Cmdlet
    )

    $context = @{
        RootPath = $RootPath; Profile = $Profile; DryRun = [bool]$DryRun; Cmdlet = $Cmdlet
        Action = if ($Profile -eq 'Restore') { 'Restore' } elseif ($Profile -eq 'Configure') { 'Configure' } elseif ($Profile -like 'Benchmark-*') { 'Benchmark' } else { 'Optimize' }
        StartedAtUtc = (Get-Date).ToUniversalTime(); Stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
        BackupPath = $null; ExportPath = $null; ReportPath = $null; LogPath = $null; Hardware = $null; ProfileDefinition = $null
        SelectedProfiles = @(); Decision = $null; Dependencies = $null; Health = $null; Benchmark = $null
        Changes = [System.Collections.ArrayList]::new(); Skipped = [System.Collections.ArrayList]::new(); Findings = [System.Collections.ArrayList]::new(); Errors = [System.Collections.ArrayList]::new()
    }
    Start-WOLog -Context $context
    return $context
}

function Add-WOFinding {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter(Mandatory)][string]$Category, [Parameter(Mandatory)][string]$Message, [string]$Severity = 'Info')
    $null = $Context.Findings.Add([pscustomobject]@{ Timestamp = (Get-Date).ToUniversalTime().ToString('o'); Category = $Category; Severity = $Severity; Message = $Message })
    Write-WOLog -Context $Context -Level $Severity -Message "[$Category] $Message"
}

function Add-WOSkip {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter(Mandatory)][string]$Target, [Parameter(Mandatory)][string]$Reason)
    $null = $Context.Skipped.Add([pscustomobject]@{ Timestamp = (Get-Date).ToUniversalTime().ToString('o'); Target = $Target; Reason = $Reason })
    Write-WOLog -Context $Context -Level Debug -Message "SKIPPED: $Target. $Reason"
}

function Add-WOErrorRecord {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter(Mandatory)][string]$Target, [Parameter(Mandatory)][string]$Message)
    $null = $Context.Errors.Add([pscustomobject]@{ Timestamp = (Get-Date).ToUniversalTime().ToString('o'); Target = $Target; Message = $Message })
    Write-WOLog -Context $Context -Level Error -Message "${Target}: $Message"
}

function Add-WOChange {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter(Mandatory)][string]$Target, [Parameter(Mandatory)][string]$Operation, [string]$PreviousValue, [string]$NewValue)
    $null = $Context.Changes.Add([pscustomobject]@{ Timestamp = (Get-Date).ToUniversalTime().ToString('o'); Target = $Target; Operation = $Operation; PreviousValue = $PreviousValue; NewValue = $NewValue })
    if ($Context.BackupPath) {
        try { @($Context.Changes) | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $Context.BackupPath 'Changes.json') -Encoding UTF8 } catch { Write-WOLog -Context $Context -Level Warn -Message "Unable to update change journal: $($_.Exception.Message)" }
    }
}

function Test-WOAdministrator {
    [CmdletBinding()]
    param()
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    return ([Security.Principal.WindowsPrincipal]::new($identity)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Test-WOCommand {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Name)
    return [bool](Get-Command -Name $Name -ErrorAction SilentlyContinue)
}

function Test-WORegistryPath {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    return Test-Path -LiteralPath $Path
}

function Test-WOSelectedProfile {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter(Mandatory)][string]$Profile)
    return [bool]($Context.SelectedProfiles -contains $Profile)
}

function Get-WORegistryValue {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Name)
    if (-not (Test-WORegistryPath -Path $Path)) { return $null }
    try { return (Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop).$Name } catch { return $null }
}

function Invoke-WOAction {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][hashtable]$Context,
        [Parameter(Mandatory)][string]$Target,
        [Parameter(Mandatory)][string]$Operation,
        [Parameter(Mandatory)][scriptblock]$ScriptBlock,
        [string]$PreviousValue = '',
        [string]$NewValue = ''
    )

    if ($Context.DryRun) {
        Write-WOLog -Context $Context -Level Info -Message "DRY-RUN: $Operation => $Target"
        Add-WOSkip -Context $Context -Target $Target -Reason 'Dry-run requested.'
        return $false
    }
    if ($Context.Cmdlet -and -not $Context.Cmdlet.ShouldProcess($Target, $Operation)) {
        Write-WOLog -Context $Context -Level Info -Message "WHATIF/SKIPPED: $Operation => $Target"
        Add-WOSkip -Context $Context -Target $Target -Reason 'WhatIf or ShouldProcess declined the action.'
        return $false
    }
    try {
        & $ScriptBlock
        Add-WOChange -Context $Context -Target $Target -Operation $Operation -PreviousValue $PreviousValue -NewValue $NewValue
        Write-WOLog -Context $Context -Level Info -Message "APPLIED: $Operation => $Target"
        return $true
    }
    catch {
        Add-WOErrorRecord -Context $Context -Target $Target -Message "FAILED: $Operation. $($_.Exception.Message)"
        return $false
    }
}

function Set-WORegistryDword {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][int]$Value)
    $previous = Get-WORegistryValue -Path $Path -Name $Name
    if ($previous -eq $Value) { Write-WOLog -Context $Context -Level Debug -Message "Already compliant: $Path\\$Name"; return }
    Invoke-WOAction -Context $Context -Target "$Path\\$Name" -Operation "Set DWORD to $Value" -PreviousValue ([string]$previous) -NewValue ([string]$Value) -ScriptBlock {
        if (-not (Test-WORegistryPath -Path $Path)) { New-Item -Path $Path -Force | Out-Null }
        New-ItemProperty -LiteralPath $Path -Name $Name -PropertyType DWord -Value $Value -Force | Out-Null
    } | Out-Null
}

function Invoke-WOExternalCommand {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter(Mandatory)][string]$FilePath, [string[]]$Arguments = @(), [Parameter(Mandatory)][string]$Description)
    Invoke-WOAction -Context $Context -Target ("$FilePath " + ($Arguments -join ' ')) -Operation $Description -ScriptBlock {
        $output = & $FilePath @Arguments 2>&1
        if ($LASTEXITCODE -ne 0) { throw ($output | Out-String) }
        Write-WOLog -Context $Context -Level Debug -Message ($output | Out-String).Trim()
    } | Out-Null
}

function Get-WOProfileOption {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context, [Parameter(Mandatory)][string]$Name, $Default = $false)
    if ($Context.ProfileDefinition -and $Context.ProfileDefinition.Options.PSObject.Properties.Name -contains $Name) { return $Context.ProfileDefinition.Options.$Name }
    return $Default
}

function Get-WOElapsedDuration {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)
    if ($Context.Stopwatch) { return $Context.Stopwatch.Elapsed.ToString() }
    return ((Get-Date).ToUniversalTime() - $Context.StartedAtUtc).ToString()
}
