# 9. PII redaction at the LLM boundary, with reversible tokens

This is the one ADR where I want to be careful, because the failure mode (PII leaking to a third-party LLM provider) has real regulatory and reputational consequences.

## The boundary

The investigation agent processes flagged transactions. Inputs include customer ID, name, email, phone, card BIN, last four digits, merchant name, transaction amount/currency/timestamp/geo, and related transaction history (which contains repeats of the above for the same customer).

Sending this directly to Azure OpenAI is wrong for three reasons:

1. **Regulatory.** GDPR, PCI-DSS, regional consumer-protection regs restrict where PII can be processed and how it's logged.
2. **Operational.** Azure OpenAI is regional and we configure no-retention, but it's still a third-party boundary from a banking-customer perspective. Reduce what crosses it.
3. **Tactical.** Prompt injection through PII fields is harder if the LLM never sees raw values.

## What we do

Field-level deterministic redaction with reversible tokens. Per-investigation salt.

- Customer ID → `CUSTOMER_<4-char hash>`
- Email → `EMAIL_<4-char hash>`
- Phone → `PHONE_<4-char hash>`
- Free-text fields → Presidio-based redactor before token insertion

The hash is HMAC-SHA256 of the value with a per-investigation salt. Same customer across different investigations gets different tokens, which means the LLM provider can't correlate across requests even if logs are inspected.

A mapping table (`token → real value`) lives in process memory for the duration of the investigation. Never persisted. The final report stored in Postgres contains the rehydrated real values, but no LLM prompt or response is logged with raw PII.

## Alternatives I rejected

**Send raw PII**: nope. Increases regulatory exposure, prompt-injection surface, log surface.

**Azure OpenAI's content filters**: detect PII; don't redact in a way that preserves the LLM's ability to reason about it. We need the LLM to refer to a specific customer consistently across the report; that requires our own tokenization.

**Fully-anonymized synthetic identifier**: strongest privacy but loses traceability for the reviewer. Reversible tokens give us both.

## Things that go wrong

- **Token collisions within an investigation**: with 4-char prefix, non-zero but small per investigation. On collision the agent raises and retries with a longer prefix. Logged as a metric.
- **Token hallucination**: the LLM produces a token that's not in the mapping. The rehydrator catches this, the agent retries with corrective context, persistent failure goes to DLQ.
- **New PII field type appears**: redactor schema is checked-in (`services/investigation-agent/pii_schema.yaml`). Unknown field types fail-safe to DLQ with an alert. Acceptable behavior — we'd rather drop a flagged event than silently leak PII.
- **Worker crash mid-investigation**: in-flight mapping table lost. Acceptable — the investigation retries from the original event, produces a new mapping, correctness preserved.

## Trade-offs I'm accepting

The redactor is real code to test and maintain. Mitigated by isolating it (`redactor.py` is ~150 lines) and high test coverage on it. The PII schema requires explicit additions; this is a feature, not a bug.

## Revisit

If Azure OpenAI ships a managed PII-tokenization feature that's a strict superset of what we built. Or if the agent grows to need cross-investigation entity continuity (tracking a single suspicious customer across many investigations), in which case the per-investigation-salt approach needs reconsidering.
