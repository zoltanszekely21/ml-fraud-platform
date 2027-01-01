# LLM evaluation strategy

## What we evaluate

The investigation agent has five dimensions worth measuring:

1. **Groundedness.** Does every factual claim in the report trace to a tool result or policy citation?
2. **Citation correctness.** When the agent cites a policy, is the citation accurate (real policy, correct section, supports the claim)?
3. **Schema compliance.** Does the output validate against the `InvestigationReport` Pydantic schema 100% of the time?
4. **Latency and cost.** p50, p95, p99, both wall-clock and token cost
5. **Subjective quality.** Does the report help a reviewer reach a decision faster than no report? (Measured via reviewer feedback, not LLM-as-judge)

## Golden dataset

A versioned set of ~200 evaluation cases stored at `tests/llm-eval/golden/`.

Each case has:

- An input `TransactionFlaggedEvent`
- Reference data: the customer history, related transactions, and policies the agent will see (so the evaluation is deterministic regardless of the live database state)
- Expected output characteristics: which policies *should* be cited (a set, not a sequence), which "recommended actions" categories should appear, expected confidence band

The golden set is curated, not auto-generated. Cases are sampled from:

- Real flagged transactions (with PII synthetically replaced), 100 cases across common patterns
- Adversarial cases, 50 cases designed to stress specific behaviors (prompt injection attempts, ambiguous transactions, missing data, conflicting evidence)
- Regression cases, 50 cases added after each production incident or feedback round, ensuring we don't regress on known issues

## Metrics

### Groundedness

For each generated report, run a separate LLM-as-judge call that takes the report and the tool results and asks: "For each factual claim in the report, is it supported by the tool results provided?"

- **Metric:** % of claims grounded, per report
- **Target:** ≥ 95% on the golden set average
- **Gate:** If average drops below 90% on a new prompt version, block the deploy

### Citation correctness

For each citation in the report:

- Does the cited policy exist? (lookup in the policy index)
- Does the cited section exist within that policy?
- Does the cited section actually support the claim it's attached to? (LLM-as-judge with the policy text + the claim)

- **Metric:** % of citations correct
- **Target:** ≥ 98%
- **Gate:** Drop below 95% blocks deploy

### Schema compliance

For each generated report, attempt Pydantic validation.

- **Metric:** % of reports passing validation on first attempt (before retry)
- **Target:** 100%
- **Gate:** Below 99% blocks deploy (with the retry mechanism, end-user impact is small, but it indicates a regression in the LLM's structured output reliability)

### Latency and cost

Run the golden set against the live agent in a sandbox environment:

- p50, p95, p99 wall-clock latency
- p50, p95, p99 total tokens (input + output)
- p50, p95, p99 cost per investigation

- **Target latency:** p99 ≤ 60s, p95 ≤ 30s
- **Target cost:** p99 ≤ $0.20, p50 ≤ $0.04
- **Gate:** Cost p99 above $0.30 blocks deploy

### Subjective quality

Reviewer feedback collected via the SOC UI: a 1-5 rating on the report's usefulness, plus optional free-text. Tracked over time. Not used as a deploy gate (too noisy for that), but used to surface trends.

## Evaluation harness

Runs in CI on every PR that touches:

- The system prompt
- Tool definitions or implementations
- The output schema
- The agent runtime

The harness:

1. Provisions ephemeral test Postgres and AI Search instances seeded with the golden-set reference data
2. Runs the agent against all 200 golden cases in parallel
3. Computes the metrics above
4. Reports the diff vs. the baseline (the metrics of the current production prompt/code) on the PR

A PR cannot merge if any gate metric regresses below threshold. The reviewer can manually override (with a documented reason) if the regression is intentional (e.g. accepting slightly higher cost for materially better groundedness).

## Production eval (shadow mode)

In addition to the offline golden set, a 1% sample of production investigations is duplicated:

- The original investigation runs as normal and reaches the reviewer
- A shadow copy runs against any prompt/code variant under test, in a separate pod
- Both reports are stored and compared offline (LLM-as-judge for quality difference, exact comparison for citation overlap)

Shadow mode catches regressions that the golden set misses because production data has variability the golden set doesn't capture.

## When NOT to use LLM-as-judge

LLM-as-judge is good enough for:

- Groundedness (the judging task is well-specified)
- Citation correctness (the judging task is well-specified)

It is *not* used for:

- Whether the report is "useful" (too subjective, judge biased toward confident-sounding reports even when wrong)
- Whether the recommended actions are "right" (depends on reviewer's actual decision, which is the ground truth)

For subjective quality, we rely on actual reviewer feedback.

## What changes when the eval reveals a regression

Standard procedure:

1. Triage: is the regression in the LLM's behavior, the tool implementations, the system prompt, the data?
2. Reproduce: isolate the smallest case that demonstrates the regression
3. Fix and add the case to the regression set
4. Run the full golden set + the new case
5. Promote if all gates pass

The regression set grows monotonically. We never remove cases, only add. This is how the platform learns from its own failures over time.
