function ConvertTo-WOHtmlSafe {
    [CmdletBinding()]
    param(
        [AllowNull()]
        [object]$Value
    )

    return [System.Security.SecurityElement]::Escape([string]$Value)
}

function New-WOOptimizationReport {

    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Context
    )

    $Stamp = Get-Date -Format "yyyyMMdd-HHmmss"

    $ReportFolder = Join-Path $Context.RootPath "Exports"

    if (!(Test-Path $ReportFolder)) {
        New-Item -ItemType Directory -Path $ReportFolder | Out-Null
    }

    $ReportFolder = Join-Path $ReportFolder "Report-$Stamp"

    New-Item -ItemType Directory -Force -Path $ReportFolder | Out-Null

    $Report = [ordered]@{

        FrameworkVersion = "2.0"

        Generated = Get-Date

        Profile = $Context.Profile

        Hardware = $Context.Hardware

        Health = $Context.Health

        Decision = $Context.Decision

        Dependencies = $Context.Dependencies

        Changes = $Context.Changes

        Skipped = $Context.Skipped

        Errors = $Context.Errors

        Findings = $Context.Findings

        Benchmark = $Context.Benchmark

    }

    $Json = Join-Path $ReportFolder "OptimizationReport.json"

    $Report |
        ConvertTo-Json -Depth 15 |
        Set-Content -Encoding UTF8 $Json

    $Markdown = Join-Path $ReportFolder "OptimizationReport.md"

    @"
# Windows LTSC Optimizer Report

Generated : $(Get-Date)

Profile : $($Context.Profile)

Applied Changes : $(@($Context.Changes).Count)

Skipped : $(@($Context.Skipped).Count)

Errors : $(@($Context.Errors).Count)

Warnings : $(@($Context.Findings).Count)

"@ | Set-Content -Encoding UTF8 $Markdown

    $Html = Join-Path $ReportFolder "OptimizationReport.html"

    $Body = @()

    $Body += "<h1>Windows LTSC Optimizer Report</h1>"
    $Body += "<hr>"
    $Body += "<h2>Summary</h2>"
    $Body += "<p>Profile : $($Context.Profile)</p>"
    $Body += "<p>Generated : $(Get-Date)</p>"
    $Body += "<p>Applied : $(@($Context.Changes).Count)</p>"
    $Body += "<p>Skipped : $(@($Context.Skipped).Count)</p>"
    $Body += "<p>Errors : $(@($Context.Errors).Count)</p>"

    $Body |
        ConvertTo-Html -Title "Optimization Report" |
        Set-Content -Encoding UTF8 $Html

    return [PSCustomObject]@{

        Directory = $ReportFolder

        Json = $Json

        Markdown = $Markdown

        Html = $Html

    }

}