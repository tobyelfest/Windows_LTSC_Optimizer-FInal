function Get-WOUpdaterTasks {
    [CmdletBinding()]
    param()
    if (-not (Test-WOCommand -Name Get-ScheduledTask)) { return @() }
    $pattern = '(?i)(GoogleUpdate|GoogleUpdater|MicrosoftEdgeUpdate|EdgeUpdate|Epic|Discord|Adobe|TikTok|Claude|Ollama)'
    return @(Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { (($_.TaskPath + $_.TaskName) -match $pattern) })
}

function Invoke-WOScheduledTaskConfiguration {
    <#
    .SYNOPSIS
    Defers recognized application updater tasks only after explicit caller approval.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)

    $tasks = Get-WOUpdaterTasks
    if (-not $tasks) { Add-WOFinding -Context $Context -Category 'ScheduledTasks' -Message 'No recognized third-party updater tasks were detected.'; return }
    Add-WOFinding -Context $Context -Category 'ScheduledTasks' -Message ("Detected {0} recognized application updater task(s)." -f $tasks.Count)
    if (-not (Get-WOProfileOption -Context $Context -Name 'DeferThirdPartyUpdaters')) {
        Add-WOFinding -Context $Context -Category 'ScheduledTasks' -Message 'Tasks were audited only. Use -DeferThirdPartyUpdaters to defer them, then restore or re-enable for maintenance.'
        return
    }
    foreach ($task in $tasks) {
        $enabled = [bool]$task.Settings.Enabled
        if (-not $enabled) { continue }
        $target = $task.TaskPath + $task.TaskName
        Invoke-WOAction -Context $Context -Target $target -Operation 'Disable application updater task' -PreviousValue 'Enabled' -NewValue 'Disabled' -ScriptBlock {
            Disable-ScheduledTask -InputObject $task -ErrorAction Stop | Out-Null
        } | Out-Null
    }
}
