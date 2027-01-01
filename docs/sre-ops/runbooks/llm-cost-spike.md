# LLM cost spike

## When this fires

- 2x baseline daily token spend → page (was ticket before 2026-04-22, see PM)
- 5x → still page, but also wake people up

## Triage in order

1. Cost dashboard: input tokens? output? both? when started? still ongoing?
2. Investigation volume up? If yes, this is downstream of legitimate volume. Check scoring-api flag rate; if flag rate up but txn rate not, dig into scoring.
3. Per-investigation token usage up?

## Decision tree

```
Token spend up
├─ Flagged txns up proportionally?
│  ├─ Yes — volume surge, verify upstream legitimate
│  └─ No — per-investigation cost up
│     ├─ Tokens-per-investigation trending up over days?
│     │  → prompt drift, review recent prompt changes
│     └─ Sudden spike?
│        → see below
```

## Sudden per-investigation spike — usual suspects

1. **Tool result bloat.** Tool started returning bigger payloads (e.g. `get_related_transactions` returns 500 instead of 50). Check a recent trace, look at tool result message sizes. Fix: tool-side pagination.
2. **Retry storm.** Structured-output retry firing for every investigation. Check `llm_structured_output_retry_rate`. If up significantly, this is it. Cause is usually a recent SDK upgrade or model change. See 2026-04-22 postmortem — same pattern.
3. **Max-turn exhaustion.** Agent hitting `MAX_TURNS` and burning tokens before giving up. Check `investigation_max_turns_exceeded_total`. Usually prompt regression.

## Sustained slow drift

Tokens-per-investigation growing over days/weeks = prompt drift. Review recent prompt changes. Tool implementations for payload growth. Consider tightening output length constraints.

## Mitigations (last resort, in order)

1. **Reduce TPM quota at the Azure OpenAI resource level.** Throttles instead of fixing — legit investigations queue. Temporary measure during active spike.
2. **Disable the agent.** Drain Event Hubs consumer group. Flagged txns queue without LLM. Reviewers operate without agent. **IC approval. Notify SOC.**
3. **Lower human-review threshold in scoring-api.** Fewer flags = fewer investigations. **Risky, may miss real fraud. Risk team approval.**

## Verify recovery

- [ ] Daily token spend trending to baseline within 24h
- [ ] Per-investigation tokens within historical p99
- [ ] Retry rate normal
- [ ] Schema compliance 100%

## Notify

- Finance for P1 cost spikes (they own the OpenAI budget)
- SOC if agent gets disabled

## Running list of causes seen

- SDK upgrade breaking structured output → schema retry storm (2026-04-22)
- Tool payload growth
- New prompt version with longer system message
- Volume surge driving proportional cost
- PTU undersized for current load (cost shifts to per-token overage)
- Abuse pattern (adversary triggering many flags — scoring-side rate limits should catch this too)
