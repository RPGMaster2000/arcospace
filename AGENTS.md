# Arcospace

Read [CODEMAP.md](CODEMAP.md) for the applicable route and its focused checks; inspect only the files needed for the task. Keep normal Starfront playtest and Developer Testing behavior separate. Do not rewrite save fixtures, alter campaign behavior, or broaden the PR without an explicit request. Report desktop, hosted CI, and physical-device observations separately.

## If a task fails or cannot be verified

1. Report the first concrete failure or blocker: command or CI job, observed result, and what remains unverified. Say explicitly when a check did not run.
2. Compare the task against the relevant rules, [CODEMAP.md](CODEMAP.md), contract, and nearest test. Distinguish missing or stale guidance, a missed rule, a code defect, and an access, tooling, or test-environment issue. Label unconfirmed causes as such.
3. Propose the smallest lasting fix: the exact doc section and replacement text, or a focused regression if the behavior is testable. Say when no doc change is needed. Do not loosen a guardrail, change an expected result merely to make CI pass, or edit docs unless that is in scope.

## Evidence for bug fixes

A plausible code defect is not necessarily the root cause of a reported bug. Green CI is not sufficient evidence of resolution unless the regression reproduces the reported symptom.

- Record the symptom and the relevant conditions, such as build, device, save or fixture, and the steps that trigger it. Where possible, show that the same check fails before the patch and passes after it. If automation cannot reproduce the symptom, verify it on the affected device or in an equivalent environment before claiming resolution. Keep CI results separate from that manual evidence.
- If you can only demonstrate a narrower defect, label the patch accordingly: **defensive fix; reported symptom unverified**. Keep the original issue open and state the smallest next check. Do not treat a synthetic proxy or a passing build as proof of the root cause.
