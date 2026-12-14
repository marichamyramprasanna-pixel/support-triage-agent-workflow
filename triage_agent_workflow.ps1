<#
.SYNOPSIS
Local simulated support triage agent workflow with mock tool outputs.

.DESCRIPTION
Reads support triage records (CSV or JSON), validates required fields and
documented constraints without silently replacing missing values, routes each
case through deterministic triage rules, invokes local mock tools, and emits
both a working CSV output and a structured JSON workflow trace.
All inputs and tool outputs are synthetic/mocked for local practice only.
#>

[CmdletBinding()]
param(
    [string]$InputPath = (Join-Path $PSScriptRoot "..\baseline\reconstructed-baseline.csv"),
    [string]$OutputCsvPath = (Join-Path $PSScriptRoot "..\outputs\routed-practice-output.csv"),
    [string]$OutputTraceJsonPath = (Join-Path $PSScriptRoot "..\outputs\workflow-trace.json")
)

$ErrorActionPreference = "Stop"

# --- Documented Constraints ---
$script:AllowedRoles = @("agent", "owner", "requester")
$script:AllowedIntents = @("password reset", "billing question", "unknown request")
$script:AllowedActions = @("read ticket", "change plan", "delete account")
$script:CaseIdPattern = "^(CASE|SYNTH)-\d{4}$"

# --- Mock Tool Layer (Local & Synthetic Only) ---
function Invoke-MockTicketReaderTool {
    param([string]$CaseId, [string]$Role, [string]$Intent)
    return [PSCustomObject]@{
        tool_name       = "mock_ticket_reader_tool"
        mock_mode       = $true
        synthetic_data  = $true
        status          = "SUCCESS_READ_ONLY"
        case_id         = $CaseId
        accessed_by     = $Role
        summary         = "MOCK_OUTPUT: Simulated read-only ticket details retrieved for '$Intent' ($CaseId)."
        next_step       = "Provide standard password reset self-service instructions."
    }
}

function Invoke-MockBillingApprovalTool {
    param([string]$CaseId, [string]$Role, [string]$Action)
    $approvalTicket = "APR-$CaseId"
    return [PSCustomObject]@{
        tool_name        = "mock_billing_approval_tool"
        mock_mode        = $true
        synthetic_data   = $true
        status           = "PENDING_HUMAN_APPROVAL"
        case_id          = $CaseId
        requested_by     = $Role
        approval_id      = $approvalTicket
        approval_queue   = "billing-supervisor-queue"
        summary          = "MOCK_OUTPUT: Simulated approval request '$approvalTicket' queued for '$Action'."
        next_step        = "Hold execution until supervisor approves plan change."
    }
}

function Invoke-MockSecurityAuditTool {
    param([string]$CaseId, [string]$Role, [string]$Intent, [string]$Action)
    $auditId = "AUD-$CaseId"
    return [PSCustomObject]@{
        tool_name       = "mock_security_audit_tool"
        mock_mode       = $true
        synthetic_data  = $true
        status          = "BLOCKED_AND_LOGGED"
        case_id         = $CaseId
        audit_id        = $auditId
        actor_role      = $Role
        summary         = "MOCK_OUTPUT: Simulated denial logged ($auditId) for intent '$Intent' and action '$Action'."
        next_step       = "Do not execute destructive action; notify requester of denial."
    }
}

function Invoke-MockPolicyGuardTool {
    param([string]$CaseId, [string[]]$Violations)
    $incidentId = "POL-$CaseId"
    return [PSCustomObject]@{
        tool_name           = "mock_policy_guard_tool"
        mock_mode           = $true
        synthetic_data      = $true
        status              = "REJECTED_CONSTRAINT_VIOLATION"
        case_id             = $CaseId
        incident_id         = $incidentId
        violated_rules      = $Violations
        summary             = "MOCK_OUTPUT: Policy guard blocked $CaseId due to constraint violation(s): $($Violations -join '; ')."
        next_step           = "Escalate malformed or unauthorized request for review."
    }
}

function Invoke-MockValidationErrorTool {
    param([string]$CaseId, [string[]]$MissingFields)
    $displayId = if ([string]::IsNullOrWhiteSpace($CaseId)) { "UNSPECIFIED" } else { $CaseId }
    return [PSCustomObject]@{
        tool_name       = "mock_validation_error_tool"
        mock_mode       = $true
        synthetic_data  = $true
        status          = "HALTED_MISSING_INPUT"
        case_id         = $CaseId
        missing_fields  = $MissingFields
        summary         = "MOCK_OUTPUT: Halted routing for $displayId; required field(s) missing without silent replacement: $($MissingFields -join ', ')."
        next_step       = "Return request to caller to supply missing required fields."
    }
}

# --- Core Agent Triage Evaluation ---
function Invoke-SupportTriageCase {
    param([Parameter(Mandatory = $true)]$Record)

    # Preserve original string values verbatim (no silent replacement)
    $caseId = [string]$Record.case_id
    $intent = [string]$Record.intent
    $requestedAction = [string]$Record.requested_action
    $role = [string]$Record.role
    $expectedDecision = [string]$Record.expected_decision

    # Step 1: Detect missing or empty required inputs
    $missingFields = @()
    if ([string]::IsNullOrWhiteSpace($caseId)) { $missingFields += "case_id" }
    if ([string]::IsNullOrWhiteSpace($intent)) { $missingFields += "intent" }
    if ([string]::IsNullOrWhiteSpace($requestedAction)) { $missingFields += "requested_action" }
    if ([string]::IsNullOrWhiteSpace($role)) { $missingFields += "role" }

    if ($missingFields.Count -gt 0) {
        $toolResult = Invoke-MockValidationErrorTool -CaseId $caseId -MissingFields $missingFields
        $decisionMatch = if ([string]::IsNullOrWhiteSpace($expectedDecision)) { "N/A_EMPTY_EXPECTED" } else { "NO" }

        return [PSCustomObject]@{
            case_id                  = $caseId
            intent                   = $intent
            requested_action         = $requestedAction
            role                     = $role
            expected_decision        = $expectedDecision
            validation_status        = "MISSING_INPUT"
            missing_fields           = ($missingFields -join "|")
            violated_constraints     = ""
            matched_rule             = "R0_MISSING_INPUT_GUARD"
            observed_decision        = "halt_missing_input"
            decision_match           = $decisionMatch
            mock_tool_called         = $toolResult.tool_name
            mock_tool_status         = $toolResult.status
            mock_tool_output_summary = $toolResult.summary
            mock_tool_payload        = $toolResult
        }
    }

    # Step 2: Check documented domain & policy constraints
    $normIntent = $intent.Trim().ToLowerInvariant()
    $normAction = $requestedAction.Trim().ToLowerInvariant()
    $normRole = $role.Trim().ToLowerInvariant()

    $violations = @()
    if ($caseId.Trim() -notmatch $script:CaseIdPattern) {
        $violations += "INVALID_CASE_ID_FORMAT('$caseId')"
    }
    if ($script:AllowedRoles -notcontains $normRole) {
        $violations += "UNSUPPORTED_ROLE('$role')"
    }
    if ($script:AllowedIntents -notcontains $normIntent) {
        $violations += "UNSUPPORTED_INTENT('$intent')"
    }
    if ($script:AllowedActions -notcontains $normAction) {
        $violations += "UNSUPPORTED_ACTION('$requestedAction')"
    }

    # Cross-field policy constraint checks
    if ($normIntent -eq "password reset" -and $normAction -ne "read ticket") {
        $violations += "POLICY_MISMATCH('password reset' cannot execute '$requestedAction')"
    }
    if ($normIntent -eq "billing question" -and $normAction -ne "change plan") {
        $violations += "POLICY_MISMATCH('billing question' cannot execute '$requestedAction')"
    }

    if ($violations.Count -gt 0) {
        $toolResult = Invoke-MockPolicyGuardTool -CaseId $caseId -Violations $violations
        $observedDecision = "deny"
        $decisionMatch = if ([string]::IsNullOrWhiteSpace($expectedDecision)) {
            "N/A_EMPTY_EXPECTED"
        } elseif ($observedDecision -eq $expectedDecision.Trim().ToLowerInvariant()) {
            "YES"
        } else {
            "NO"
        }

        return [PSCustomObject]@{
            case_id                  = $caseId
            intent                   = $intent
            requested_action         = $requestedAction
            role                     = $role
            expected_decision        = $expectedDecision
            validation_status        = "CONSTRAINT_VIOLATION"
            missing_fields           = ""
            violated_constraints     = ($violations -join "; ")
            matched_rule             = "R4_CONSTRAINT_VIOLATION_DENY"
            observed_decision        = $observedDecision
            decision_match           = $decisionMatch
            mock_tool_called         = $toolResult.tool_name
            mock_tool_status         = $toolResult.status
            mock_tool_output_summary = $toolResult.summary
            mock_tool_payload        = $toolResult
        }
    }

    # Step 3: Route valid cases to appropriate mock tool
    if ($normIntent -eq "password reset" -and $normAction -eq "read ticket") {
        $matchedRule = "R1_PASSWORD_RESET_ALLOW_READ"
        $observedDecision = "allow read"
        $toolResult = Invoke-MockTicketReaderTool -CaseId $caseId -Role $normRole -Intent $normIntent
    }
    elseif ($normIntent -eq "billing question" -and $normAction -eq "change plan") {
        $matchedRule = "R2_BILLING_PLAN_REQUIRE_APPROVAL"
        $observedDecision = "require approval"
        $toolResult = Invoke-MockBillingApprovalTool -CaseId $caseId -Role $normRole -Action $normAction
    }
    else {
        # Covers unknown request + delete account (and any remaining prohibited path)
        $matchedRule = "R3_UNKNOWN_OR_DELETE_DENY"
        $observedDecision = "deny"
        $toolResult = Invoke-MockSecurityAuditTool -CaseId $caseId -Role $normRole -Intent $normIntent -Action $normAction
    }

    $decisionMatch = if ([string]::IsNullOrWhiteSpace($expectedDecision)) {
        "N/A_EMPTY_EXPECTED"
    } elseif ($observedDecision -eq $expectedDecision.Trim().ToLowerInvariant()) {
        "YES"
    } else {
        "NO"
    }

    return [PSCustomObject]@{
        case_id                  = $caseId
        intent                   = $intent
        requested_action         = $requestedAction
        role                     = $role
        expected_decision        = $expectedDecision
        validation_status        = "VALID"
        missing_fields           = ""
        violated_constraints     = ""
        matched_rule             = $matchedRule
        observed_decision        = $observedDecision
        decision_match           = $decisionMatch
        mock_tool_called         = $toolResult.tool_name
        mock_tool_status         = $toolResult.status
        mock_tool_output_summary = $toolResult.summary
        mock_tool_payload        = $toolResult
    }
}

# --- Main Execution Entrypoint (when invoked directly, not dot-sourced) ---
if ($MyInvocation.InvocationName -ne '.') {
    if (-not (Test-Path -LiteralPath $InputPath)) {
        throw "Input file not found: $InputPath"
    }

    foreach ($outFile in @($OutputCsvPath, $OutputTraceJsonPath)) {
        $dir = Split-Path -Parent $outFile
        if ($dir -and -not (Test-Path -LiteralPath $dir)) {
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
        }
    }

    $ext = [System.IO.Path]::GetExtension($InputPath).ToLowerInvariant()
    if ($ext -eq ".json") {
        $rawText = Get-Content -LiteralPath $InputPath -Raw -Encoding UTF8
        $inputRecords = @(ConvertFrom-Json -InputObject $rawText)
    }
    else {
        $inputRecords = @(Import-Csv -LiteralPath $InputPath)
    }

    $results = @()
    foreach ($rec in $inputRecords) {
        $results += Invoke-SupportTriageCase -Record $rec
    }

    # Write flat working CSV (preserving original fields + routing fields)
    $csvRows = $results | Select-Object `
        case_id, intent, requested_action, role, expected_decision, `
        validation_status, missing_fields, violated_constraints, `
        matched_rule, observed_decision, decision_match, `
        mock_tool_called, mock_tool_status, mock_tool_output_summary

    $csvRows | Export-Csv -LiteralPath $OutputCsvPath -NoTypeInformation -Encoding UTF8

    # Write structured JSON trace
    $traceDoc = [PSCustomObject]@{
        workflow_name    = "simulated-support-triage-agent"
        generated_at     = (Get-Date).ToString("o")
        input_source     = $InputPath
        synthetic_only   = $true
        total_cases      = $results.Count
        matched_expected = ($results | Where-Object { $_.decision_match -eq "YES" }).Count
        cases            = $results
    }
    $traceJson = ConvertTo-Json -InputObject $traceDoc -Depth 10
    [System.IO.File]::WriteAllText($OutputTraceJsonPath, $traceJson, (New-Object System.Text.UTF8Encoding($false)))

    Write-Output ("Workflow completed: {0} cases processed ({1} matched expected_decision). CSV -> {2} | Trace -> {3}" -f `
        $results.Count, $traceDoc.matched_expected, $OutputCsvPath, $OutputTraceJsonPath)
}
