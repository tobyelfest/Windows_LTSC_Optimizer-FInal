function Get-WOInstalledSoftware {
    [CmdletBinding()]
    param()

    $paths = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )

    $software = [System.Collections.Generic.List[string]]::new()

    foreach ($path in $paths) {
        if (-not (Test-Path -LiteralPath $path)) { continue }

        foreach ($item in (Get-ItemProperty -Path $path -ErrorAction SilentlyContinue)) {
            if ($null -eq $item) { continue }

            $prop = $item.PSObject.Properties['DisplayName']
            if ($null -eq $prop) { continue }

            $displayName = [string]$prop.Value
            if ([string]::IsNullOrWhiteSpace($displayName)) { continue }

            $software.Add($displayName.Trim())
        }
    }

    return @($software | Sort-Object -Unique)
}

function Get-WOProcessorGeneration {
    [CmdletBinding()]
    param([string]$Name)
    if ($Name -match 'Ryzen\s+(\d)\d{3,4}') {
        $series = [int]$Matches[1]
        $zen = switch ($series) { 7 { 'Zen 4-class' } 5 { 'Zen 3-class' } 3 { 'Zen 2-class' } default { 'AMD Ryzen generation not classified' } }
        return "Ryzen $series-series / $zen"
    }
    if ($Name -match 'i[3579]-([0-9]{1,2})') { return "Intel Core generation $($Matches[1])" }
    return 'Not classified from processor name'
}

function Get-WORamGeneration {
    [CmdletBinding()]
    param([object[]]$Modules)
    $types = @($Modules | ForEach-Object { [int]$_.SMBIOSMemoryType } | Sort-Object -Unique)
    $labels = foreach ($type in $types) {
        switch ($type) {
            24 { 'DDR3' }
            26 { 'DDR4' }
            34 { 'DDR5' }
            default { if ($type -gt 0) { "SMBIOS-$type" } }
        }
    }
    if ($labels) { return ($labels -join ', ') }
    return 'Not reported'
}

function Get-WODevicePresence {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Class)
    if (-not (Test-WOCommand -Name Get-PnpDevice)) { return $null }
    try { return [bool](Get-PnpDevice -Class $Class -PresentOnly -ErrorAction Stop | Where-Object { $_.Status -eq 'OK' }) } catch { return $null }
}

function Get-WOHardwareInventory {
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)

    $os = Get-CimInstance Win32_OperatingSystem
    $computer = Get-CimInstance Win32_ComputerSystem
    $processors = @(Get-CimInstance Win32_Processor | Select-Object Name, NumberOfCores, NumberOfLogicalProcessors, MaxClockSpeed, Manufacturer)
    $video = @(Get-CimInstance Win32_VideoController | Select-Object Name, DriverVersion, AdapterRAM, CurrentHorizontalResolution, CurrentVerticalResolution, CurrentRefreshRate)
    $disks = @(Get-CimInstance Win32_DiskDrive | Select-Object Model, InterfaceType, MediaType, Size, FirmwareRevision)
    $adapters = @(Get-CimInstance Win32_NetworkAdapter | Where-Object { $_.PhysicalAdapter -and $_.NetEnabled } | Select-Object Name, MACAddress, Speed, NetConnectionStatus)
    $memoryModules = @(Get-CimInstance Win32_PhysicalMemory | Select-Object Manufacturer, Capacity, Speed, ConfiguredClockSpeed, SMBIOSMemoryType)
    $software = Get-WOInstalledSoftware
    $featureState = if (Test-WOCommand -Name Get-WindowsOptionalFeature) { Get-WindowsOptionalFeature -Online -FeatureName Microsoft-Hyper-V-All -ErrorAction SilentlyContinue } else { $null }
    $deviceGuard = Get-CimInstance Win32_DeviceGuard -Namespace root\Microsoft\Windows\DeviceGuard -ErrorAction SilentlyContinue
    $inventory = [pscustomobject]@{
        OperatingSystem = [pscustomobject]@{ Caption = $os.Caption; Version = $os.Version; Build = $os.BuildNumber; Uefi = (Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State'); SecureBoot = $null }
        CPU = [pscustomobject]@{ Processors = $processors; Generation = (($processors | ForEach-Object { Get-WOProcessorGeneration -Name $_.Name }) -join '; ') }
        Memory = [pscustomobject]@{ TotalGB = [math]::Round($computer.TotalPhysicalMemory / 1GB, 2); Modules = $memoryModules; Generation = Get-WORamGeneration -Modules $memoryModules; ChannelCount = $memoryModules.Count }
        GPU = [pscustomobject]@{ Adapters = $video; Nvidia = [bool]($video.Name -match 'NVIDIA'); AMD = [bool]($video.Name -match 'AMD|Radeon') }
        Storage = [pscustomobject]@{ Disks = $disks; PhysicalDisks = @(if (Test-WOCommand -Name Get-PhysicalDisk) { Get-PhysicalDisk -ErrorAction SilentlyContinue | Select-Object FriendlyName, BusType, MediaType, HealthStatus, OperationalStatus, Size } else { @() }) }
        Network = $adapters
        Monitor = @(Get-CimInstance Win32_DesktopMonitor -ErrorAction SilentlyContinue | Select-Object Name, ScreenWidth, ScreenHeight, RefreshRate)
        HyperV = [pscustomobject]@{ Enabled = [bool]($featureState -and $featureState.State -eq 'Enabled'); Vbs = [bool]($deviceGuard -and [int]$deviceGuard.VirtualizationBasedSecurityStatus -eq 2) }
        Devices = [pscustomobject]@{ Bluetooth = Get-WODevicePresence -Class 'Bluetooth'; Printer = if (Test-WOCommand -Name Get-Printer) { [bool](Get-Printer -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch 'Microsoft Print to PDF|Microsoft XPS|OneNote' }) } else { $null } }
        Software = [pscustomobject]@{ Docker = [bool]($software -match '^Docker Desktop'); WSL = [bool](Test-WOCommand -Name wsl.exe); MySQL = [bool]($software -match 'MySQL'); NodeJS = [bool]($software -match 'Node.js'); Python = [bool]($software -match 'Python'); VSCode = [bool]($software -match 'Visual Studio Code'); Ollama = [bool]($software -match 'Ollama'); Claude = [bool]($software -match 'Claude'); OBS = [bool]($software -match 'OBS Studio'); TikTokLiveStudio = [bool]($software -match 'TikTok LIVE Studio'); Steam = [bool]($software -match '^Steam$|Steam'); Discord = [bool]($software -match '^Discord$|Discord'); RiotClient = [bool]($software -match 'Riot Client') }
    }
    try { $inventory.OperatingSystem.SecureBoot = [bool](Confirm-SecureBootUEFI -ErrorAction Stop) } catch { $inventory.OperatingSystem.SecureBoot = $null }
    Add-WOFinding -Context $Context -Category 'Hardware' -Message ("Detected CPU: {0}; RAM: {1} GB {2}; GPU(s): {3}" -f (($processors.Name -join '; '), $inventory.Memory.TotalGB, $inventory.Memory.Generation, ($video.Name -join '; ')))
    return $inventory
}

function Get-WOProfileDefinition {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$RootPath, [Parameter(Mandatory)][string]$Profile)
    $path = Join-Path (Join-Path $RootPath 'Profiles') ("$Profile.json")
    if (-not (Test-Path -LiteralPath $path)) { throw "Profile definition not found: $path" }
    return (Get-Content -LiteralPath $path -Raw | ConvertFrom-Json)
}
