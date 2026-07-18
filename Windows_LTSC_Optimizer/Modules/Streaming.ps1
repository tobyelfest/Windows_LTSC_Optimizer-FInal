function Invoke-WOStreamingAssessment {
    <#
    .SYNOPSIS
    Records streaming dependencies and safe operational guidance without changing OBS or driver settings.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Context)

    if (-not (Test-WOSelectedProfile -Context $Context -Profile 'Streaming')) { return }
    $software = $Context.Hardware.Software
    Add-WOFinding -Context $Context -Category 'Streaming' -Message "OBS detected: $($software.OBS); TikTok LIVE Studio detected: $($software.TikTokLiveStudio). Audio, Windows Audio, GPU services, and networking remain enabled."
    Add-WOFinding -Context $Context -Category 'Streaming' -Message 'On a GTX 1050 Ti, test NVENC with a conservative output resolution/bitrate and close browser tabs before live sessions. Do not run a local AI model or Docker build concurrently on 8 GB RAM.'
    Add-WOFinding -Context $Context -Category 'Streaming' -Message 'Use the platform ingest test and OBS Stats window to diagnose dropped frames; Windows registry priority/MMCSS changes are not applied because they can harm audio and capture reliability.'
}
