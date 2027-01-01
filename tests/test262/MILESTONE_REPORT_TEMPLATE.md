# Test262 Milestone Report Template

Use this template for milestone/full Test262 runs. Do not present a curated
subset as a full Test262 run.

## Metadata

- Date:
- Mode: `full` (`--include-all`) / `curated-es5` / `curated-es2015+subset`
- Command:
- Test262 path:
- Test262 commit:
- FPC version:
- OS / CPU:
- CorvusJS commit:
- Runner script:

## Artifacts

- JSON summary:
- JSONL per-run results (`file:mode -> pass/fail/skip/timeout/crash`):
- CSV excluded files (`file,reason,category`):
- CSV failures:
- Log (`start/end, command, environment`):

## Totals

- Files:
- Runs:
- Passed:
- Failed:
- Timeout:
- Crash:
- Parse errors:
- Excluded fixtures:
- Exclusions by category (`host-required`, `feature-not-implemented`,
  `known-failure`, `harness-limitation`, `fixture`):

## Delta

- Baseline artifact:
- Common-run regressions:
- Fixed cases:
- New failures (drift/new cases only):

## Notes

- State explicitly if this is a whole-corpus measurement that includes
  out-of-scope tests.
- Every exclusion has one reason and a removal condition.
- Timeout/crash/assertion/runtime failure are failures, not exclusions.
