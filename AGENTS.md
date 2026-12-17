# Arcospace

Read [CODEMAP.md](CODEMAP.md) for the applicable route and its focused checks; inspect only the files needed for the task. Keep normal Starfront playtest and Developer Testing behavior separate. Do not rewrite save fixtures, alter campaign behavior, or broaden the PR without an explicit request. Report desktop, hosted CI, and physical-device observations separately.

## If a task fails or cannot be verified

1. Report the first concrete failure or blocker: command or CI job, observed result, and what remains unverified. Say explicitly when a check did not run.
2. Compare the task against the relevant rules, [CODEMAP.md](CODEMAP.md), contract, and nearest test. Distinguish missing or stale guidance, a missed rule, a code defect, and an access, tooling, or test-environment issue. Label unconfirmed causes as such.
3. Propose the smallest lasting fix: the exact doc section and replacement text, or a focused regression if the behavior is testable. Say when no doc change is needed. Do not loosen a guardrail, change an expected result merely to make CI pass, or edit docs unless that is in scope.
