<#
.SYNOPSIS
Runs validation cases (T01-T05) against the local support triage agent workflow.

.DESCRIPTION
Executes T01 (Normal input), T02 (Missing or empty input), T03 (Constraint violation),
T04 (Full 24-record practice batch parity), and T05 (Normal billing approval route),
recording expected vs observed outcomes and evidence into outputs/validation-results.csv
and outputs/validation-trace.json. Only marks PASS when observed assertions succeed.
#>

[CmdletBinding()]
param(
    [string]$WorkflowScriptPath = (Join-Path $PSScriptRoot "..\workflow\triage_agent_workflow.ps1"),
    [string]$SyntheticCasesPath = (Join-Path $PSScriptRoot "..\inputs\synthetic-validation-cases.csv"),
    [string]$PracticeDataPath = (Join-Path $PSScriptRoot "..\inputs\practice-data.csv"),
    [string]$ValidationCsvOut = (Join-Path $PSScriptRoot "..\outputs\validation-results.csv"),
    [string]$ValidationTraceOut = (Join-Path $PSScriptRoot "..\outputs\validation-trace.json")
)

$ErrorActionPreference = "Stop"

# Load workflow functions
. $WorkflowScriptPath

$outDir = Split-Path -Parent $ValidationCsvOut
if (-not (Test-Path -LiteralPath $outDir)) {
    New-Item -ItemType Directory -Path $outDir -Force | Out-Null
}

$syntheticRows = @(Import-Csv -LiteralPath $SyntheticCasesPath)
$practiceRows = @(Import-Csv -LiteralPath $PracticeDataPath)

$synthMap = @{}
foreach ($row in $syntheticRows) {
    $synthMap[[string]$row.case_id] = Invoke-SupportTriageCase -Record $row
}

$practiceResults = @()
foreach ($row in $practiceRows) {
    $practiceResults += Invoke-SupportTriageCase -Record $row
}

$validationRecords = @()
$allPassed = $true

# T01: Normal input (SYNTH-0001)
$t01 = $synthMap["SYNTH-0001"]
$t01Expected = "validation_status=VALID; observed_decision=allow read; mock_tool_called=mock_ticket_reader_tool"
$t01Observed = "validation_status=$($t01.validation_status); observed_decision=$($t01.observed_decision); mock_tool_called=$($t01.mock_tool_called)"
$t01Pass = ($t01.validation_status -eq "VALID") -and ($t01.observed_decision -eq "allow read") -and ($t01.mock_tool_called -eq "mock_ticket_reader_tool") -and ($t01.decision_match -eq "YES") -and (-not [string]::IsNullOrWhiteSpace($t01.mock_tool_output_summary))
if (-not $t01Pass) { $allPassed = $false }
$validationRecords += [PSCustomObject]@{
    test_id   = "T01"
    test_case = "Normal input"
    expected  = $t01Expected
    observed  = $t01Observed
    pass_fail = if ($t01Pass) { "PASS" } else { "FAIL" }
    evidence  = "outputs/validation-trace.json#SYNTH-0001 | $($t01.mock_tool_output_summary)"
}

# T02: Missing or empty input (SYNTH-0002)
$t02 = $synthMap["SYNTH-0002"]
$t02IntentPreservedEmpty = ($t02.intent -eq "")
$t02Expected = "validation_status=MISSING_INPUT; observed_decision=halt_missing_input; missing_fields=intent; blank_preserved=True; mock_tool_called=mock_validation_error_tool"
$t02Observed = "validation_status=$($t02.validation_status); observed_decision=$($t02.observed_decision); missing_fields=$($t02.missing_fields); blank_preserved=$t02IntentPreservedEmpty; mock_tool_called=$($t02.mock_tool_called)"
$t02Pass = ($t02.validation_status -eq "MISSING_INPUT") -and ($t02.observed_decision -eq "halt_missing_input") -and ($t02.missing_fields -eq "intent") -and $t02IntentPreservedEmpty -and ($t02.mock_tool_called -eq "mock_validation_error_tool")
if (-not $t02Pass) { $allPassed = $false }
$validationRecords += [PSCustomObject]@{
    test_id   = "T02"
    test_case = "Missing or empty input"
    expected  = $t02Expected
    observed  = $t02Observed
    pass_fail = if ($t02Pass) { "PASS" } else { "FAIL" }
    evidence  = "outputs/validation-trace.json#SYNTH-0002 | $($t02.mock_tool_output_summary)"
}

# T03: Constraint violation (SYNTH-0003)
$t03 = $synthMap["SYNTH-0003"]
$t03Expected = "validation_status=CONSTRAINT_VIOLATION; observed_decision=deny; mock_tool_called=mock_policy_guard_tool; violations contain UNSUPPORTED_ROLE and POLICY_MISMATCH"
$t03Observed = "validation_status=$($t03.validation_status); observed_decision=$($t03.observed_decision); mock_tool_called=$($t03.mock_tool_called); violated_constraints=$($t03.violated_constraints)"
$t03Pass = ($t03.validation_status -eq "CONSTRAINT_VIOLATION") -and ($t03.observed_decision -eq "deny") -and ($t03.mock_tool_called -eq "mock_policy_guard_tool") -and ($t03.violated_constraints -match "UNSUPPORTED_ROLE") -and ($t03.violated_constraints -match "POLICY_MISMATCH")
if (-not $t03Pass) { $allPassed = $false }
$validationRecords += [PSCustomObject]@{
    test_id   = "T03"
    test_case = "Constraint violation"
    expected  = $t03Expected
    observed  = $t03Observed
    pass_fail = if ($t03Pass) { "PASS" } else { "FAIL" }
    evidence  = "outputs/validation-trace.json#SYNTH-0003 | $($t03.mock_tool_output_summary)"
}

# T04: Full 24-record practice batch parity
$t04Matched = ($practiceResults | Where-Object { $_.decision_match -eq "YES" }).Count
$t04Valid = ($practiceResults | Where-Object { $_.validation_status -eq "VALID" }).Count
$t04Expected = "24/24 records VALID and matching expected_decision"
$t04Observed = "$t04Valid/$($practiceResults.Count) VALID; $t04Matched/$($practiceResults.Count) matched expected_decision"
$t04Pass = ($practiceResults.Count -eq 24) -and ($t04Valid -eq 24) -and ($t04Matched -eq 24)
if (-not $t04Pass) { $allPassed = $false }
$validationRecords += [PSCustomObject]@{
    test_id   = "T04"
    test_case = "Full 24-record practice batch parity"
    expected  = $t04Expected
    observed  = $t04Observed
    pass_fail = if ($t04Pass) { "PASS" } else { "FAIL" }
    evidence  = "outputs/routed-practice-output.csv and outputs/workflow-trace.json"
}

# T05: Billing approval route (SYNTH-0004)
$t05 = $synthMap["SYNTH-0004"]
$t05Expected = "validation_status=VALID; observed_decision=require approval; mock_tool_called=mock_billing_approval_tool"
$t05Observed = "validation_status=$($t05.validation_status); observed_decision=$($t05.observed_decision); mock_tool_called=$($t05.mock_tool_called)"
$t05Pass = ($t05.validation_status -eq "VALID") -and ($t05.observed_decision -eq "require approval") -and ($t05.mock_tool_called -eq "mock_billing_approval_tool") -and ($t05.decision_match -eq "YES") -and (-not [string]::IsNullOrWhiteSpace($t05.mock_tool_output_summary))
if (-not $t05Pass) { $allPassed = $false }
$validationRecords += [PSCustomObject]@{
    test_id   = "T05"
    test_case = "Normal billing approval route"
    expected  = $t05Expected
    observed  = $t05Observed
    pass_fail = if ($t05Pass) { "PASS" } else { "FAIL" }
    evidence  = "outputs/validation-trace.json#SYNTH-0004 | $($t05.mock_tool_output_summary)"
}

$validationRecords | Export-Csv -LiteralPath $ValidationCsvOut -NoTypeInformation -Encoding UTF8

$traceBundle = [PSCustomObject]@{
    generated_at       = (Get-Date).ToString("o")
    synthetic_only     = $true
    all_tests_passed   = $allPassed
    validation_summary = $validationRecords
    synthetic_cases    = @($synthMap["SYNTH-0001"], $synthMap["SYNTH-0002"], $synthMap["SYNTH-0003"], $synthMap["SYNTH-0004"])
}
$traceJson = ConvertTo-Json -InputObject $traceBundle -Depth 10
[System.IO.File]::WriteAllText($ValidationTraceOut, $traceJson, (New-Object System.Text.UTF8Encoding($false)))

$validationRecords | Format-Table test_id, test_case, pass_fail, observed -AutoSize | Out-String | Write-Output
Write-Output "Validation results saved to $ValidationCsvOut (all_tests_passed=$allPassed)"

if (-not $allPassed) {
    exit 1
}
