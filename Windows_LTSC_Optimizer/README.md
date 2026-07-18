# Windows LTSC Optimizer

Windows LTSC Optimizer is a PowerShell 5.1 framework for Windows 10/11 client systems. It is designed for stability first: every state-changing action is behind PowerShell `ShouldProcess`, logged, precedes a rollback backup, and can be previewed with `-WhatIf` or `-DryRun`.

It is deliberately not a “debloat” script. It does not kill processes, delete AppX packages, edit BCD, disable Windows Update/Defender/BITS/Event Log/DNS/DHCP/Audio/WMI/RPC, force driver registry profiles, or apply undocumented latency tweaks. A lower service count is not accepted as evidence of a faster or safer computer.

## Supported target

The framework validates administrator elevation and Windows client build 19041 or later. Windows 10 Enterprise LTSC 2021 (build 19044), UEFI, Secure Boot, AMD Ryzen, NVIDIA GTX 1050 Ti, NVMe, Ethernet, Docker/WSL, OBS, and local-AI software are detected dynamically; no target-specific value is hard-coded into a system setting.

On an 8 GB system, the highest-impact recommendation is workload control: keep a system-managed pagefile and Memory Compression enabled, limit Docker/WSL resources, use small local models, and avoid running AI inference, game capture, Docker builds, and browser-heavy applications together.

## Quick start

Open **Windows PowerShell as Administrator** in the project directory.

```powershell
# Capture a baseline first.
.\Benchmark.ps1 -Label Before

# Show every planned change without changing the computer.
.\Optimize.ps1 -Profile Gaming -WhatIf

# Framework-level non-mutating run (also skips the backup write).
.\Optimize.ps1 -Profile Balanced -DryRun

# Apply a profile. A timestamped backup is mandatory before changes.
.\Optimize.ps1 -Profile Gaming

# Capture comparable results after a restart and normal idle period.
.\Benchmark.ps1 -Label After
```

Profiles are `Balanced`, `Gaming`, `Streaming`, `Development`, and `AI`. Development keeps Docker, Hyper-V, WSL, MySQL, Node.js, Python, and VS Code intact. AI keeps Ollama and related local-inference software intact. Gaming/Streaming select the existing High Performance plan; other profiles retain Balanced. Ultimate Performance is offered only when it already exists:

```powershell
.\Optimize.ps1 -Profile Gaming -UseUltimatePerformance
```

The optional flags below have explicit trade-offs and are never profile defaults:

```powershell
# Defers recognized app updater tasks/services until you re-enable or restore them.
.\Optimize.ps1 -Profile Balanced -DeferThirdPartyUpdaters

# Disable a device capability only when you do not use it.
.\Optimize.ps1 -Profile Gaming -DisableBluetooth -DisablePrinting

# Disable only a startup value you have reviewed. The separator is a pipe.
.\Optimize.ps1 -Profile Balanced -DisableStartupEntry 'HKCU|Discord'

# Submit a supported NVMe ReTrim now; Windows already schedules maintenance normally.
.\Optimize.ps1 -Profile Balanced -RunReTrim

# Configure a reduced hiberfile so Fast Startup can be used; it removes full Hibernate support.
.\Optimize.ps1 -Profile Balanced -EnableFastStartup
```

## Rollback

Each non-dry run writes `Backups\yyyyMMdd-HHmmss\` before the first configuration action. It includes policy/Run-key registry exports, an exact snapshot of values the framework can change, a change journal, service startup state, scheduled-task enablement state, startup inventory, the active power plan, a manifest, and a backup-specific restore launcher. Restore it with:

```powershell
.\Restore.ps1 -BackupPath .\Backups\20260718-120000 -WhatIf
.\Restore.ps1 -BackupPath .\Backups\20260718-120000
```

Restart after a restore when policy or service start-mode changes require it. Generated logs are in `Logs`; machine-readable run summaries and benchmarks are in `Exports`.

## What this framework changes

| Area | Change | Safety boundary |
| --- | --- | --- |
| Game capture | Disables Windows Game Recording/Broadcasting only when the profile requests it. | Game Bar capture is unavailable; third-party capture remains untouched. |
| Privacy | Uses policy keys for Advertising ID, tailored experiences, Activity History, Cortana, and Search suggestions. | Local Start/Search remains available. |
| Diagnostic data | On Enterprise/Education, requests diagnostic-data level `0` (Security). | Windows Update, Defender, Event Log, BITS, networking, and telemetry service dependencies remain enabled. |
| Services | Defers only optional Fax, Maps, Retail Demo, and Xbox services; Bluetooth/Spooler require flags. | No active process is killed; protected services are hard-denied. |
| Tasks/updaters | Audits recognized vendor updater tasks. | Deferral needs `-DeferThirdPartyUpdaters`; restore/re-enable during maintenance. |
| Storage | Checks NTFS TRIM and can enable it only if it is disabled; optional ReTrim for NVMe. | No defrag of SSD, no storage-driver registry values, no indexing-service removal. |
| Power | Activates an existing Windows Balanced/High/Ultimate plan. | No BCD edits, hidden power-value writes, or scheme duplication. |

## Explicit non-tweaks

The following items are intentionally reported rather than modified: `MenuShowDelay`, `AutoEndTasks`, `HungAppTimeout`, `WaitToKillServiceTimeout`, `NetworkThrottlingIndex`, `SystemResponsiveness`, custom MMCSS values, Disable MPO, HAGS registry toggles, “NTFS performance” registry keys, TCP registry packs, timer-resolution tools, pagefile shrinking, Memory Compression disabling, SysMain disabling, and NVIDIA profile registry settings. They are commonly circulated but are not safe, universal, supported performance controls.

For real bottlenecks, collect a before/after benchmark under comparable idle conditions. The benchmark measures CPU idle, available memory, commit, running services/processes, disk latency/queue, last boot/shutdown event data, and gateway ping. It does **not** invent a DPC-latency value; it recommends workload-specific tracing instead.

## Layout

```text
Windows_LTSC_Optimizer/
  Optimize.ps1              # profile runner
  Restore.ps1               # rollback runner
  Benchmark.ps1             # non-mutating measurement runner
  Modules/                  # one responsibility per PowerShell module script
  Profiles/                 # JSON profile definitions
  Tests/                    # non-mutating Pester smoke tests
  Backups/ Logs/ Exports/   # generated, ignored except .gitkeep
```

## Validation before release

The included smoke tests validate the project layout, PowerShell parsing, module loading, protected-service deny-list, and profile safety defaults without changing Windows. Run them with Pester:

```powershell
Invoke-Pester .\Tests\Framework.Tests.ps1
```

## Microsoft references

- [Game Recording and Broadcasting / AllowGameDVR policy](https://learn.microsoft.com/en-us/windows/client-management/mdm/policy-csp-applicationmanagement#allowgamedvr)
- [Diagnostic-data AllowTelemetry policy and Enterprise/Education level 0 limitation](https://learn.microsoft.com/en-us/windows/client-management/mdm/policy-csp-system#allowtelemetry)
- [Activity Feed policy and registry mapping](https://learn.microsoft.com/en-gb/windows/privacy/manage-connections-from-windows-operating-system-components-to-microsoft-services)
- [Powercfg command-line options, including hibernate and hiberfile type](https://learn.microsoft.com/en-us/windows-hardware/design/device-experiences/powercfg-command-line-options)
- [Windows system power states and reduced hiberfile behavior](https://learn.microsoft.com/en-us/windows/win32/power/system-power-states)
- [FSUtil behavior, including `DisableDeleteNotify` / TRIM](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/fsutil-behavior)

## License

MIT. See [LICENSE](LICENSE).
