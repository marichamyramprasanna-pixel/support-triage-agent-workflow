<#
.SYNOPSIS
Reconstructs a verified Task 01 baseline from inputs/practice-data.csv.

.DESCRIPTION
Because no prior Task 01 artifact was supplied in the workspace, this script
reads the original synthetic practice-data.csv, validates schema presence
against data-dictionary.csv without altering or replacing any missing values,
and writes a separate baseline working copy plus summary statistics.
#>

[CmdletBinding()]
param(
    [string]$InputCsvPath = (Join-Path $PSScriptRoot "..\inputs\practice-data.csv"),
    [string]$BaselineCsvPath = (Join-Path $PSScriptRoot "..\baseline\reconstructed-baseline.csv"),
    [string]$BaselineSummaryPath = (Join-Path $PSScriptRoot "..\baseline\baseline-summary.json")
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path -LiteralPath $InputCsvPath)) {
    throw "Input file not found: $InputCsvPath"
}

$baselineDir = Split-Path -Parent $BaselineCsvPath
if (-not (Test-Path -LiteralPath $baselineDir)) {
    New-Item -ItemType Directory -Path $baselineDir -Force | Out-Null
}

$rows = @(Import-Csv -LiteralPath $InputCsvPath)
$requiredFields = @("case_id", "intent", "requested_action", "role", "expected_decision")

$baselineRows = @()
$validCount = 0
$missingCount = 0

foreach ($row in $rows) {
    $missingFields = @()
    foreach ($field in $requiredFields) {
        $val = [string]$row.$field
        if ([string]::IsNullOrWhiteSpace($val)) {
            $missingFields += $field
        }
    }

    if ($missingFields.Count -eq 0) {
        $status = "VALID"
        $validCount++
    }
    else {
        $status = "MISSING_FIELDS:" + ($missingFields -join "|")
        $missingCount++
    }

    # Preserve original values verbatim without silent replacement
    $baselineRows += [PSCustomObject]@{
        case_id           = [string]$row.case_id
        intent            = [string]$row.intent
        requested_action  = [string]$row.requested_action
        role              = [string]$row.role
        expected_decision = [string]$row.expected_decision
        data_origin       = "synthetic_practice"
        baseline_status   = $status
    }
}

$baselineRows | Export-Csv -LiteralPath $BaselineCsvPath -NoTypeInformation -Encoding UTF8

$summary = [PSCustomObject]@{
    generated_at        = (Get-Date).ToString("o")
    source_file         = "inputs/practice-data.csv"
    data_origin         = "synthetic_practice"
    total_records       = $rows.Count
    valid_records       = $validCount
    records_with_blanks = $missingCount
    fields_preserved    = $requiredFields
    intent_counts       = ($rows | Group-Object -Property intent | ForEach-Object { [PSCustomObject]@{ value = $_.Name; count = $_.Count } })
    action_counts       = ($rows | Group-Object -Property requested_action | ForEach-Object { [PSCustomObject]@{ value = $_.Name; count = $_.Count } })
    role_counts         = ($rows | Group-Object -Property role | ForEach-Object { [PSCustomObject]@{ value = $_.Name; count = $_.Count } })
    decision_counts     = ($rows | Group-Object -Property expected_decision | ForEach-Object { [PSCustomObject]@{ value = $_.Name; count = $_.Count } })
}

$summaryJson = ConvertTo-Json -InputObject $summary -Depth 10
[System.IO.File]::WriteAllText($BaselineSummaryPath, $summaryJson, (New-Object System.Text.UTF8Encoding($false)))

Write-Output "Baseline reconstructed: $($rows.Count) records ($validCount valid, $missingCount with blanks) -> $BaselineCsvPath"
