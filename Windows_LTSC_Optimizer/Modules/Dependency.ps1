function Add-WODependencyRule {
    <#
    .SYNOPSIS
    Safely adds a dependency rule without creating duplicates.
    #>

    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Collections.ArrayList]$Rules,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Service,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Reason
    )

    foreach ($rule in $Rules) {
        if ($rule.Service -eq $Service) {
            return
        }
    }

    $null = $Rules.Add([pscustomobject]@{
        Service = $Service
        Reason  = $Reason
    })
}

function Get-WODependencyAnalysis {
    <#
    .SYNOPSIS
    Maps detected applications and hardware to services the optimizer must preserve.

    .DESCRIPTION
    This analysis is defensive only. It never enables, disables, starts,
    stops, or installs Windows services.
    #>

    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Context,

        [AllowNull()]
        [object]$UserConfiguration
    )

    $rules = [System.Collections.ArrayList]::new()

    $software = $Context.Hardware.Software
    $devices  = $Context.Hardware.Devices

    $dockerRequested = $false
    if ($software) {
        $dockerRequested = $software.Docker
    }
    if ($UserConfiguration -and $UserConfiguration.UseDocker) {
        $dockerRequested = $true
    }

    $hyperVRequested = $false
    if ($Context.Hardware.HyperV) {
        $hyperVRequested = $Context.Hardware.HyperV.Enabled
    }
    if ($UserConfiguration -and $UserConfiguration.UseHyperV) {
        $hyperVRequested = $true
    }

    if ($dockerRequested -or $hyperVRequested -or ($software -and $software.WSL)) {

        foreach ($service in @(
            'vmcompute',
            'vmms',
            'LxssManager',
            'hns'
        )) {

            Add-WODependencyRule `
                -Rules $rules `
                -Service $service `
                -Reason 'Docker, Hyper-V, or WSL dependency'
        }
    }

    if ($software -and ($software.MySQL -or ($UserConfiguration -and $UserConfiguration.UseMySQL))) {

        $mysqlServices = @(
            Get-CimInstance Win32_Service -ErrorAction SilentlyContinue |
            Where-Object {
                $_.Name -match '(?i)^mysql' -or
                $_.DisplayName -match '(?i)mysql'
            } |
            Select-Object -ExpandProperty Name
        )

        if ($mysqlServices.Count -gt 0) {

            foreach ($service in $mysqlServices) {

                Add-WODependencyRule `
                    -Rules $rules `
                    -Service $service `
                    -Reason 'MySQL dependency'
            }

        }
        else {

            Add-WODependencyRule `
                -Rules $rules `
                -Service 'MySQL*' `
                -Reason 'MySQL dependency (service not detected)'
        }
    }

    if ($software -and (
        $software.OBS -or
        $software.TikTokLiveStudio -or
        ($UserConfiguration -and $UserConfiguration.UseOBS)
    )) {

        foreach ($service in @(
            'Audiosrv',
            'AudioEndpointBuilder'
        )) {

            Add-WODependencyRule `
                -Rules $rules `
                -Service $service `
                -Reason 'Streaming audio dependency'
        }
    }

    if ($devices -and (
        $devices.Bluetooth -or
        ($UserConfiguration -and $UserConfiguration.UseBluetooth)
    )) {

        Add-WODependencyRule `
            -Rules $rules `
            -Service 'bthserv' `
            -Reason 'Bluetooth device detected'
    }

    if ($devices -and (
        $devices.Printer -or
        ($UserConfiguration -and $UserConfiguration.UsePrinter)
    )) {

        Add-WODependencyRule `
            -Rules $rules `
            -Service 'Spooler' `
            -Reason 'Printer detected'
    }

    foreach ($rule in $rules) {

        Add-WOFinding `
            -Context $Context `
            -Category 'Dependencies' `
            -Message ("Preserve {0}: {1}" -f $rule.Service, $rule.Reason)
    }

    return [pscustomobject]@{
        PreservedServices     = @($rules | ForEach-Object { $_.Service })
        Rules                 = @($rules)
        DockerOrVirtualization = ($dockerRequested -or $hyperVRequested -or ($software -and $software.WSL))
        BluetoothInUse        = [bool]($devices -and $devices.Bluetooth)
        PrintingInUse         = [bool]($devices -and $devices.Printer)
    }
}

function Test-WODependencyProtectedService {

    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Context,

        [Parameter(Mandatory)]
        [string]$Name
    )

    if (-not $Context.Dependencies) {
        return $false
    }

    foreach ($service in $Context.Dependencies.PreservedServices) {

        if ($service -eq $Name) {
            return $true
        }

        if ($service.Contains('*') -and ($Name -like $service)) {
            return $true
        }
    }

    return $false
}