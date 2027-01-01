# Model Card / System Card: investigation-agent-v1

## Overview

| Field | Value |
|---|---|
| System name | `investigation-agent` |
| Version | 1.0.0 |
| Type | LLM-based agent with three tools and structured output |
| Base LLM | Azure OpenAI deployment `gpt-4o-investigation` (GPT-4 class) |
| Embedding model | `text-embedding-3-large` |
| Owner | ML Platform team + Fraud Investigations team (jointly) |
| Deployment | Kubernetes Deployment in the `llm` namespace |

## Intended use

- **Intended:** Draft an investigation report for a flagged transaction, summarizing customer context, related transactions, applicable policies, and recommended next steps. The output supports a human reviewer's decision.
- **Not intended:** Make fraud determinations. Take any automated action on the customer or transaction. Operate without human review of its output.

## Inputs

- A `TransactionFlaggedEvent` (transaction ID, customer ID, score, flagging reason)
- Read-only tool access to: customer history, related transactions, policy index

PII is redacted before entering the LLM prompt; see `docs/security/pii-handling.md`.

## Outputs

A structured `InvestigationReport` (see `docs/llm/agent-design.md` for the full schema):

- Customer context summary
- Transaction analysis
- Related transactions of note
- Applicable policies with citations
- Recommended actions
- Confidence level (low/medium/high)

The schema is enforced, the system cannot return unstructured output. The agent is incapable of returning anything that doesn't validate against the Pydantic schema.

## Performance

### Golden set (200 cases)

| Metric | Target | Latest |
|---|---|---|
| Schema compliance (first attempt) | ≥ 99% | 99.5% |
| Groundedness (% claims supported by tool results) | ≥ 95% | 96.8% |
| Citation correctness | ≥ 98% | 98.4% |
| Latency p99 | ≤ 60s | 38s |
| Latency p50 | ≤ 20s | 14s |
| Cost per investigation p99 | ≤ $0.20 | $0.11 |
| Cost per investigation p50 | ≤ $0.04 | $0.03 |

### Production (rolling 7 days)

Tracked on a Datadog dashboard. Reviewer-feedback subjective score over time is the long-running signal for whether the system is helping.

## Limitations

1. **Cannot perform fraud determinations.** By design. The system surfaces evidence; it does not decide.
2. **Latency tail.** Azure OpenAI throttling produces long tails (>2 minutes occasionally). The system retries up to 3 times before DLQing.
3. **PII redaction relies on a known schema.** New fields containing PII that aren't in `pii-schema.yaml` won't be redacted automatically. The system fail-safes by dropping the event to DLQ if it encounters an unmapped field type from a tool.
4. **Citations are LLM-attested.** Citation correctness is gated at evaluation time, but the agent's per-request citation accuracy isn't checked in real time. Reviewers are instructed to verify before relying on citations for material decisions.
5. **Subject to LLM provider availability.** If Azure OpenAI is unavailable, no investigations are drafted; flagged transactions queue and the reviewer works without LLM assistance.

## Failure modes

- **Tool call fails**, Agent produces partial report with explicit "data unavailable" markers
- **LLM returns malformed structured output**, Retry once with corrective context; persistent failure → DLQ
- **Token hallucination** (LLM uses a redaction token not in the mapping), Retry with corrective context; persistent → DLQ
- **PII redactor encounters unknown field type**, Fail-safe: DLQ, alert; human inspection required
- **Max turns exceeded**, Bounded agent loop hits its turn limit (default 5) → DLQ for inspection

## Security considerations

- **Prompt injection**, Free-text fields (merchant names, transaction descriptions) are escaped before insertion into the prompt; structured output schema constrains the LLM's response shape so common injection patterns can't override the system's behavior
- **PII redaction**, Reversible tokenization (see `docs/security/pii-handling.md`)
- **Tool boundary**, All tools are read-only; no tool can mutate customer or transaction state
- **Network egress**, The `llm` namespace can only reach Azure OpenAI and Azure AI Search FQDNs

## Ethical considerations

- **No automated action.** The system never declines a transaction, blocks a customer, or initiates a chargeback. Those decisions stay with humans.
- **PII handling.** Customer PII is not retained in LLM logs (Azure OpenAI configured for no-retention; prompts contain only tokens).
- **Bias.** The LLM may have biases inherited from its training. Mitigation: the system surfaces evidence and citations rather than judgments; the human reviewer is the safeguard against biased recommendations.

## Update cadence

- **System prompt changes:** Reviewed via PR with mandatory evaluation suite. Roughly monthly cadence based on reviewer feedback and observed failure modes.
- **Model version changes:** When Azure OpenAI releases a new model deployment that we want to adopt, the new model is shadow-tested on production traffic for ≥ 1 week before any promotion.
- **Tool changes:** Each tool implementation is versioned independently; changes require evaluation suite to pass.

## Operational metrics tracked

- Investigation count, success/DLQ rate
- Latency distribution (p50, p95, p99)
- Token usage per investigation
- Cost per investigation
- LLM call retry rate
- Tool call latency per tool
- Reviewer feedback score over time
- Citation correctness (sampled, post-hoc verification)

All in Datadog dashboards under `llm/investigation-agent`.

## Contact

`ml-platform@example.com` for platform issues; `fraud-investigations@example.com` for reviewer feedback (placeholders).
