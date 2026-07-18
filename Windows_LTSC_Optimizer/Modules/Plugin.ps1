function Get-WOPlugins {
    <#
    .SYNOPSIS
    Discovers local, manifest-based optimizer plugins without executing them.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$RootPath)
    $pluginRoot = Join-Path $RootPath 'Plugins'
    if (-not (Test-Path -LiteralPath $pluginRoot)) { return @() }
    $plugins = foreach ($manifestPath in Get-ChildItem -LiteralPath $pluginRoot -Filter 'plugin.json' -Recurse -File -ErrorAction SilentlyContinue) {
        try {
            $manifest = Get-Content -LiteralPath $manifestPath.FullName -Raw | ConvertFrom-Json -ErrorAction Stop
            if (-not $manifest.Id -or -not $manifest.EntryScript -or -not $manifest.EntryPoint) { throw 'Id, EntryScript, and EntryPoint are required.' }
            if ($manifest.EntryScript -match '[\\/]{2}|\.\.') { throw 'EntryScript must resolve within the plugin folder.' }
            [pscustomobject]@{ Manifest = $manifest; Directory = $manifestPath.DirectoryName; ManifestPath = $manifestPath.FullName; Valid = $true; Error = $null }
        }
        catch { [pscustomobject]@{ Manifest = $null; Directory = $manifestPath.DirectoryName; ManifestPath = $manifestPath.FullName; Valid = $false; Error = $_.Exception.Message } }
    }
    return @($plugins)
}

function Invoke-WOPlugins {
    <#
    .SYNOPSIS
    Runs trusted local plugin entry points after manifest and path validation.
    .DESCRIPTION
    Plugins are local extension code. Only install plugins you trust; they execute with the same rights as the optimizer.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)
    foreach ($plugin in Get-WOPlugins -RootPath $Context.RootPath) {
        if (-not $plugin.Valid) { Add-WOFinding -Context $Context -Category 'Plugins' -Severity Warn -Message "Ignored invalid plugin manifest '$($plugin.ManifestPath)': $($plugin.Error)"; continue }
        $manifest = $plugin.Manifest
        if ($manifest.PSObject.Properties.Name -contains 'Enabled' -and -not [bool]$manifest.Enabled) { Add-WOSkip -Context $Context -Target $manifest.Id -Reason 'Plugin is disabled in its manifest.'; continue }
        if ($manifest.PSObject.Properties.Name -contains 'SupportedProfiles' -and $manifest.SupportedProfiles.Count -gt 0 -and -not @($Context.SelectedProfiles | Where-Object { $manifest.SupportedProfiles -contains $_ })) { Add-WOSkip -Context $Context -Target $manifest.Id -Reason 'Plugin does not apply to the selected profile combination.'; continue }
        $entryPath = Join-Path $plugin.Directory $manifest.EntryScript
        if (-not (Test-Path -LiteralPath $entryPath -PathType Leaf)) { Add-WOFinding -Context $Context -Category 'Plugins' -Severity Warn -Message "Plugin '$($manifest.Id)' entry script is missing."; continue }
        try {
            . $entryPath
            $entryPoint = Get-Command -Name $manifest.EntryPoint -CommandType Function -ErrorAction Stop
            & $entryPoint -Context $Context -Manifest $manifest
            Add-WOFinding -Context $Context -Category 'Plugins' -Message "Plugin '$($manifest.Id)' completed."
        }
        catch { Add-WOErrorRecord -Context $Context -Target $manifest.Id -Message "Plugin failed: $($_.Exception.Message)" }
    }
}
