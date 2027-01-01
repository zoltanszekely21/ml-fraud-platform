# Investigation agent design

## Purpose

When the scoring model flags a transaction for human review (typically 2-5% of transactions), the investigation agent drafts a report that helps the SOC reviewer decide. The reviewer always decides; the agent never decides.

The report covers:

- **Customer context.** Recent transaction patterns, typical merchant categories, geographic patterns
- **Transaction analysis.** What's unusual about *this* transaction relative to the customer's history and to similar customers
- **Related transactions.** Other transactions in the same time window from the same customer or to the same merchant
- **Policy citations.** Which policies and SOPs are relevant; quoted with citations
- **Recommended actions.** A short list of next steps for the reviewer

## Output schema

```python
class InvestigationReport(BaseModel):
    transaction_id: str
    customer_context: CustomerContext
    transaction_analysis: TransactionAnalysis
    related_transactions: list[RelatedTransaction]
    applicable_policies: list[PolicyCitation]
    recommended_actions: list[RecommendedAction]
    confidence: ConfidenceLevel  # one of low | medium | high
    redaction_tokens_used: list[str]  # for audit
```

The structured output schema is enforced via Pydantic and Azure OpenAI's `response_format` parameter. The LLM cannot return an unstructured response; if it tries, the SDK raises and we retry with corrective context.

## Tools

Three tools, all read-only.

### `get_customer_history(customer_id: str, days: int = 30) -> CustomerHistory`

- Postgres query against the `customers` and `transactions` tables
- Returns a summary: transaction count, total volume, top merchants, geographic spread, declined-rate, dispute-rate
- PII fields (name, email, phone) are *not* included in the returned object, the agent never sees them

### `get_related_transactions(customer_id: str, window_days: int = 7) -> list[Transaction]`

- Postgres query against the `transactions` table
- Returns up to 50 most recent transactions in the window, ordered by timestamp desc
- Customer ID is the redacted token version; the tool resolves it internally

### `search_policies(query: str, top_k: int = 5) -> list[PolicyExcerpt]`

- Hybrid search (vector + BM25) against Azure AI Search index `policies-v1`
- Returns up to 5 most relevant policy excerpts with metadata (policy ID, section, last updated)
- Used for citation and to inform the recommended actions

Tools are called via Azure OpenAI's function calling. The LLM decides which to call and in what order; the agent runtime executes them. Independent tool calls run in parallel.

## Execution model

```python
async def investigate(event: TransactionFlaggedEvent) -> InvestigationReport:
    # 1. Set up PII boundary
    redactor = PIIRedactor(salt=secrets.token_hex(16))

    # 2. Build initial context (already-redacted)
    context = await build_initial_context(event, redactor)

    # 3. Plan + execute loop
    messages = [
        {"role": "system", "content": SYSTEM_PROMPT},
        {"role": "user", "content": render_context(context)},
    ]

    for _ in range(MAX_TURNS):  # bounded loop, default 5
        response = await openai_client.chat.completions.create(
            model=DEPLOYMENT,
            messages=messages,
            tools=TOOL_SCHEMAS,
            response_format=...
        )

        if response.choices[0].finish_reason == "stop":
            break

        # Execute tool calls in parallel
        tool_results = await asyncio.gather(*[
            execute_tool(tc, redactor)
            for tc in response.choices[0].message.tool_calls
        ])
        messages.extend([...])

    # 4. Parse structured output
    report = InvestigationReport.model_validate_json(response.choices[0].message.content)

    # 5. Rehydrate PII
    return redactor.rehydrate(report)
```

The actual implementation is in `services/investigation-agent/agent.py`.

## Bounded turns

`MAX_TURNS = 5` prevents runaway agent loops. In practice the agent completes in 2-3 turns:

1. Initial response with tool calls for all three tools
2. Response after tool results, either the final report, or one targeted follow-up tool call
3. Final report

If the agent doesn't produce a report within 5 turns, the agent runtime fails the request with a `MaxTurnsExceeded` error. This is logged and the message goes to the DLQ for inspection. In practice this happens <0.1% of the time and almost always indicates a malformed event.

## System prompt

The system prompt is concise and is checked into version control at `services/investigation-agent/prompts/system.md`. It:

- States the agent's role as a draft-writer for a human reviewer
- Defines the available tools and when to use each
- Instructs the agent that all customer identifiers will be tokens (e.g. `CUSTOMER_A37F`) and that this is by design
- Requires citations for any policy claim
- Requires explicit "data not available" language when a tool fails or returns empty results
- Forbids the agent from making categorical fraud determinations, the reviewer decides

The full prompt is in the repo. Changes to it go through code review and trigger the evaluation suite (see `docs/evaluation/llm-eval-strategy.md`).

## Cost and latency budget

Per investigation, target:

- p50: $0.04, 15s
- p99: $0.20, 60s

Cost dominated by output tokens (the report is ~500-1500 tokens). Token usage logged per investigation; budget alerts fire at 2x and 5x p99 over a rolling 24-hour window.

## What the agent is not allowed to do

- **Make fraud determinations.** The output schema has no "is fraud: yes/no" field. The agent surfaces evidence; the reviewer decides.
- **Issue refunds, charge-backs, or block customers.** No write tools. Read-only.
- **Reach external APIs not in the allow-list.** Network policy enforces this at the cluster level (see `docs/architecture/security-view.md`).
- **Bypass PII redaction.** The redactor is in the agent runtime, not the LLM's responsibility. Even if the LLM "asks" for raw PII (it shouldn't, given the system prompt), the agent doesn't have an unredacted code path to give it.

These restrictions are technical, not just procedural. The agent's deployment denies it the capabilities to violate them.
