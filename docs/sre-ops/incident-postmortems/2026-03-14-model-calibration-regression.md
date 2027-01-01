# Postmortem: 2026-03-14 — calibration regression on v23

**Author**: zs
**Status**: closed, action items tracked under PLAT-308

## TL;DR

Promoted v23 of fraud-scorer. Champion/challenger gate passed. 30 minutes into canary, score-distribution monitor flagged a KS-test breach. Auto-rollback triggered. We ate ~30 minutes of bad scoring on ~12k transactions, estimated $4-8k in elevated false-positive cost. Root cause: isotonic calibrator over-fit because the calibration hold-out wasn't stratified and a random-seed change pulled a skewed slice.

No customer-visible outage. The auto-rollback worked exactly as designed.

## Timeline (UTC)

```
12:00  training workflow kicks off (drift event from previous day)
13:45  workflow done, v23 registered as candidate
13:50  promoter passes v23
14:22  v23 → Production
14:23  reconciler updates InferenceService
14:25  KServe canary at 10%
14:52  score-distribution KS test breaches (D = 0.18, threshold 0.15)
14:53  auto-rollback fires, traffic back to v22
14:54  on-call paged
15:09  rough hypothesis: calibrator path
17:30  postmortem call
~next day  fixes shipped
```

## What actually happened

v23's discrimination was slightly better than v22 (AUC-PR 0.71 → 0.73). The Brier score regression was small enough to pass the gate (within the allowable 5%). What was different was the *shape* of the score distribution at the high end. The isotonic calibrator was systematically pushing scores in the 0.85-0.95 range upward, so transactions that should have scored ~0.7 were coming out at ~0.9. Decline threshold is 0.95, review threshold is 0.7. So a chunk of "should be reviewed" became "should be declined". False positive cost went up.

The isotonic calibrator is fit on a 5% hold-out of training data. The hold-out wasn't stratified by score quantile. A random-seed change earlier in the week (a small refactor — completely unrelated) shifted which records ended up in the hold-out, and this run happened to land a slice over-weighted toward high-score examples. Calibrator over-fit to that slice.

## Why champion/challenger missed it

- AUC-PR is rank-based, calibration changes don't move it
- Precision-at-recall is fine because the relative ordering is fine
- Brier score did move but within the 5% budget
- Score distribution comparison wasn't part of the offline gate. Only the canary watcher had it.

I knew about this gap in theory. We hadn't gotten around to closing it. This incident is what made me close it.

## Why the canary caught it

The KS test in the canary watcher compares the new revision's production score distribution against the previous revision's. v23 was producing a noticeably different shape than v22 on real traffic; that's a near-perfect drift signal because the input distributions are identical (same traffic, same time window).

## What we changed

| Item | Status |
|---|---|
| Add score-distribution KS test to offline champion/challenger gate | Done |
| Stratify the calibration hold-out by score quantile | Done |
| Pin the random seed in the calibration step (was pinned everywhere else, this was an oversight) | Done |
| Add per-quantile calibration plots to the model card auto-generation | Done |
| Reduce default canary window from 30min to 15min (still enough signal at our volume) | Done |
| Add `score_distribution_psi_vs_previous` to the offline gate | Done |
| Catalog this in the training pipeline's known-failures section | Done |

PLAT-308 tracks all of these.

## Lessons (the ones I actually want to remember)

1. **Offline gates have to mirror what canary catches.** Anything canary catches that offline doesn't is a gap.
2. **AUC-PR is necessary but not sufficient.** Calibration is a first-class promotion concern. Treating it like a secondary metric was wrong.
3. **Pin every seed, every time.** A "small refactor" caused this. There are no small refactors when you're in the calibration path.
4. **Random seed changes belong in the commit message.** If "I changed the seed" had been in the description, we would have caught this in review.

## What I'm proud of

The system did its job. Auto-rollback fired in 60 seconds. No human in the rollback loop. The investigation took time because the root cause was subtle, not because the system was hard to operate. That's what the platform is supposed to do.

## What I'm not proud of

I knew about the offline-vs-canary gap and hadn't closed it. PLAT-148 (the "expand offline gates to match canary watcher" ticket) had been sitting in the backlog for 6 weeks. Always-close gaps that incidents would expose. Don't wait.
