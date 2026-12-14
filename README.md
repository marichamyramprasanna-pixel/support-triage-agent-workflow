# Simulated Support Triage Agent Workflow (Task 02)

> **Synthetic Practice Notice:** All inputs, identifiers, routing decisions, and tool outputs in this repository are **100% synthetic/mocked** for a simulated internship exercise. No real customer records, credentials, API keys, or production systems are used.

---

## 1. Overview

This project implements a local, reproducible **support triage agent workflow with mock tool outputs** (`workflow/triage_agent_workflow.ps1`) using the supplied `practice-data.csv` (24 records, 5 fields) and `data-dictionary.csv`.

It fulfills all Task 02 requirements:
- Preserves original inputs verbatim in `inputs/`.
- Reconstructs a verified Task 01 baseline in `baseline/` before running routing.
- Validates required fields and documented constraints **without silently replacing missing values**.
- Routes requests deterministically and invokes local mock tools returning structured synthetic payloads.
- Produces identifiable working CSV/JSON outputs and reproducible validation evidence (`T01`–`T05`) in `outputs/`.

---

## 2. Directory & File Structure

| Path | Purpose | Status |
| :--- | :--- | :--- |
| `inputs/practice-data.csv` | Original 24-record practice input (unmodified) | Original |
| `inputs/practice-data.json` | Original JSON copy of practice input (unmodified) | Original |
| `inputs/data-dictionary.csv` | Field definitions and meaning/units (unmodified) | Original |
| `inputs/validation-template.csv` | Original validation test template (unmodified) | Original |
| `inputs/synthetic-validation-cases.csv` | Clearly labeled synthetic cases (`SYNTH-0001`–`SYNTH-0004`, `SYNTHETIC_TEST_DATA`) for edge-case testing | Synthetic test input |
| `baseline/reconstructed-baseline.csv` | Separate working baseline reconstructed from `practice-data.csv` with `data_origin` and `baseline_status` | Generated |
| `baseline/baseline-summary.json` | Record counts and value distributions from the reconstructed baseline | Generated |
| `workflow/build_baseline.ps1` | Script that reconstructs the Task 01 baseline from `inputs/practice-data.csv` | Deliverable |
| `workflow/triage_agent_workflow.ps1` | Core local agent routing workflow and mock tool implementations | Deliverable |
| `tests/run_validation.ps1` | Automated validation suite (`T01`–`T05`) checking expected vs. observed outcomes | Deliverable |
| `outputs/routed-practice-output.csv` | Working routing output for all 24 practice records | Working output |
| `outputs/workflow-trace.json` | Full original-to-output JSON trace with mock tool payloads for all 24 records | Working output |
| `outputs/validation-results.csv` | Completed validation table (`validation-template.csv` format) with observed results & evidence | Evidence |
| `outputs/validation-trace.json` | Detailed trace and mock tool payloads for `SYNTH-0001`–`SYNTH-0004` | Evidence |
| `outputs/execution-log.txt` | Captured console execution log (UTF-8) from the latest run | Evidence |

---

## 3. Data Dictionary & Documented Constraints

Field names and units are preserved directly from `inputs/data-dictionary.csv`:

| Field | Example | Meaning / Unit | Documented Constraints |
| :--- | :--- | :--- | :--- |
| `case_id` | `CASE-0001` | Synthetic identifier; preserve as text | Required, non-empty, matches `^(CASE\|SYNTH)-\d{4}$` |
| `intent` | `password reset` | Intent; fictional practice value | Required, non-empty, one of `password reset`, `billing question`, `unknown request` |
| `requested_action` | `read ticket` | Requested action; fictional practice value | Required, non-empty, one of `read ticket`, `change plan`, `delete account` |
| `role` | `agent` | Role; fictional practice value | Required, non-empty, one of `agent`, `owner`, `requester` |
| `expected_decision` | `allow read` | Expected decision; fictional practice value | Preserved verbatim for parity comparison; never silently imputed if empty |

### Policy & Integrity Constraints
1. **No Silent Imputation:** If any required field (`case_id`, `intent`, `requested_action`, `role`) is blank/whitespace, the original blank string is preserved in output, `validation_status` is set to `MISSING_INPUT`, and routing halts via `mock_validation_error_tool`.
2. **Cross-Field Policy Rules:**
   - `password reset` is only permitted with `read ticket` (`allow read`).
   - `billing question` is only permitted with `change plan` (`require approval`).
   - `unknown request` and `delete account` are always denied (`deny`).
   - Any unsupported `role`, `intent`, `requested_action`, invalid `case_id`, or cross-field policy mismatch triggers `CONSTRAINT_VIOLATION` and routes to `deny` via `mock_policy_guard_tool`.

---

## 4. Original-to-Output Agent Workflow

```mermaid
flowchart TD
    A["Original Input: inputs/practice-data.csv (24 records)"] --> B["Stage 1: Reconstruct Baseline (workflow/build_baseline.ps1)"]
    B --> C["baseline/reconstructed-baseline.csv"]
    C --> D["Stage 2: Missing/Empty Field Check (no silent replacement)"]
    D -- "Missing required field(s)" --> E["R0: halt_missing_input -> mock_validation_error_tool"]
    D -- "All required fields present" --> F["Stage 3: Domain & Policy Constraint Check"]
    F -- "Violates allowed values or policy" --> G["R4: deny (CONSTRAINT_VIOLATION) -> mock_policy_guard_tool"]
    F -- "Valid record" --> H["Stage 4: Triage Routing"]
    H -- "password reset + read ticket" --> I["R1: allow read -> mock_ticket_reader_tool"]
    H -- "billing question + change plan" --> J["R2: require approval -> mock_billing_approval_tool"]
    H -- "unknown request / delete account" --> K["R3: deny -> mock_security_audit_tool"]
    E --> L["Stage 5: Persist Working CSV + Full JSON Trace (outputs/)"]
    G --> L
    I --> L
    J --> L
    K --> L
```

### Mock Tools Implemented
All tools run locally in `workflow/triage_agent_workflow.ps1` and tag every payload with `"mock_mode": true` and `"synthetic_data": true`:
- `mock_ticket_reader_tool`: Simulates read-only ticket retrieval (`SUCCESS_READ_ONLY`).
- `mock_billing_approval_tool`: Simulates queuing a plan-change approval request (`PENDING_HUMAN_APPROVAL`).
- `mock_security_audit_tool`: Simulates blocking and logging high-risk/unknown requests (`BLOCKED_AND_LOGGED`).
- `mock_policy_guard_tool`: Simulates blocking schema/role/policy constraint violations (`REJECTED_CONSTRAINT_VIOLATION`).
- `mock_validation_error_tool`: Simulates halting on missing required inputs without silent replacement (`HALTED_MISSING_INPUT`).

---

## 5. Tools & Setup (Reproducibility)

- **Runtime:** Windows PowerShell 5.1 (built into Windows; no third-party packages, network access, or API keys required).
- **Commands to reproduce from the project root:**

```powershell
# 1. Reconstruct baseline from inputs/practice-data.csv
powershell -ExecutionPolicy Bypass -File .\workflow\build_baseline.ps1

# 2. Run the local agent routing workflow on the baseline
powershell -ExecutionPolicy Bypass -File .\workflow\triage_agent_workflow.ps1

# 3. Run validation tests (T01-T05) and write outputs/validation-results.csv
powershell -ExecutionPolicy Bypass -File .\tests\run_validation.ps1
```

---

## 6. Validation Results & Evidence

All validation cases were executed after the final workflow edit (see `outputs/validation-results.csv`, `outputs/validation-trace.json`, and `outputs/execution-log.txt`):

| `test_id` | `test_case` | Expected | Observed | Result | Evidence |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `T01` | Normal input | `VALID`, `allow read`, `mock_ticket_reader_tool` | `VALID`, `allow read`, `mock_ticket_reader_tool` | **PASS** | `outputs/validation-trace.json#SYNTH-0001` |
| `T02` | Missing or empty input | `MISSING_INPUT`, `halt_missing_input`, `intent` blank preserved (`True`), `mock_validation_error_tool` | `MISSING_INPUT`, `halt_missing_input`, `missing_fields=intent`, `blank_preserved=True`, `mock_validation_error_tool` | **PASS** | `outputs/validation-trace.json#SYNTH-0002` |
| `T03` | Constraint violation | `CONSTRAINT_VIOLATION`, `deny`, `mock_policy_guard_tool`, flags `UNSUPPORTED_ROLE` & `POLICY_MISMATCH` | `CONSTRAINT_VIOLATION`, `deny`, `mock_policy_guard_tool`, `UNSUPPORTED_ROLE('guest'); POLICY_MISMATCH(...)` | **PASS** | `outputs/validation-trace.json#SYNTH-0003` |
| `T04` | Full 24-record practice batch parity | `24/24` `VALID` and matching `expected_decision` | `24/24 VALID; 24/24 matched expected_decision` | **PASS** | `outputs/routed-practice-output.csv`, `outputs/workflow-trace.json` |
| `T05` | Normal billing approval route | `VALID`, `require approval`, `mock_billing_approval_tool` | `VALID`, `require approval`, `mock_billing_approval_tool` | **PASS** | `outputs/validation-trace.json#SYNTH-0004` |

---

## 7. Assumptions & Limitations

### Assumptions
- Because no preceding Task 01 artifact was present in the folder, a baseline (`baseline/reconstructed-baseline.csv`) was reconstructed directly from `inputs/practice-data.csv` before routing.
- In `practice-data.csv`, `allow read`, `require approval`, and `deny` depend on the `(intent, requested_action)` pair across all three roles (`agent`, `owner`, `requester`).
- Synthetic test identifiers use the `SYNTH-####` prefix to remain clearly distinguishable from `CASE-####` practice records.

### Limitations
- **Deterministic Rules Only:** Routing uses explicit policy rules rather than a live LLM API call so the workflow remains 100% local, offline, credential-free, and deterministic.
- **Mocked Tool Side Effects:** Mock tools return simulated JSON payloads and do not mutate any external ticketing, billing, or identity system.
- **Closed Domain:** Intents, actions, and roles outside the documented allow-lists are treated as `CONSTRAINT_VIOLATION` and denied rather than heuristically reclassified.
- **Windows PowerShell Target:** Scripts target Windows PowerShell 5.1 (`powershell.exe`); on macOS/Linux they require PowerShell 7 (`pwsh`).
