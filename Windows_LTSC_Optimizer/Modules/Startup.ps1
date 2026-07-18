function Get-WOStartupEntries {
    [CmdletBinding()]
    param()
    $entries = [System.Collections.ArrayList]::new()
    foreach ($item in @(
        @{ Scope = 'HKCU'; Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' },
        @{ Scope = 'HKLM'; Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' }
    )) {
        if (-not (Test-WORegistryPath $item.Path)) { continue }
        $properties = Get-ItemProperty -LiteralPath $item.Path
        foreach ($property in $properties.PSObject.Properties | Where-Object { $_.Name -notmatch '^PS' }) {
            $null = $entries.Add([pscustomobject]@{ Type = 'RegistryRun'; Scope = $item.Scope; Name = $property.Name; Command = [string]$property.Value })
        }
    }
    foreach ($folder in @((Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup'), (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\StartUp'))) {
        Get-ChildItem -LiteralPath $folder -ErrorAction SilentlyContinue | ForEach-Object { $null = $entries.Add([pscustomobject]@{ Type = 'StartupFolder'; Scope = $folder; Name = $_.Name; Command = $_.FullName }) }
    }
    return @($entries)
}

function Disable-WOStartupEntry {
    <#
    .SYNOPSIS
    Removes one specifically named Run value after the framework has created a backup.
    .DESCRIPTION
    This is deliberately not called by a profile. Review Get-WOStartupEntries and invoke it only for a known nonessential entry.
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    param([Parameter(Mandatory)][hashtable]$Context, [ValidateSet('HKCU', 'HKLM')][string]$Scope, [Parameter(Mandatory)][string]$Name)
    $path = if ($Scope -eq 'HKCU') { 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' } else { 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' }
    $value = Get-WORegistryValue -Path $path -Name $Name
    if ($null -eq $value) { throw "Startup entry '$Name' was not found in $Scope." }
    if (-not $Context.BackupPath -and -not $Context.DryRun -and -not $WhatIfPreference) { throw 'Create a framework backup before disabling a startup entry.' }
    Invoke-WOAction -Context $Context -Target "$Scope Run\\$Name" -Operation 'Remove explicitly selected startup entry' -PreviousValue ([string]$value) -NewValue '' -ScriptBlock { Remove-ItemProperty -LiteralPath $path -Name $Name -ErrorAction Stop } | Out-Null
}

function Invoke-WOStartupAudit {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)
    $entries = Get-WOStartupEntries
    Add-WOFinding -Context $Context -Category 'Startup' -Message ("Detected {0} Run/startup-folder entries. Profiles do not remove startup entries automatically; use Disable-WOStartupEntry for a reviewed item." -f $entries.Count)
}
