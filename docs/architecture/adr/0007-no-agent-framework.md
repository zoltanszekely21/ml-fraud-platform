# 7. No agent framework

I'm using the Azure OpenAI SDK directly. No LangGraph, no LangChain, no Semantic Kernel.

The investigation agent has three read-only tools and one structured output. Total agent code is ~250 lines. There is no problem here that a framework solves.

## Why the frameworks are wrong for this

**LangGraph**: state machine vocabulary (channels, reducers, state schemas) for what's a three-step loop. Adds debugging surface where I want clarity. Breaking changes happen.

**LangChain**: known operational hazard. The most common shape of "I built it in a weekend and now I can't operate it" is LangChain in production. AgentExecutor's loop is opaque enough that retry semantics, latency budgets, and cost ceilings become guesswork.

**Semantic Kernel**: Microsoft, fits the Azure ecosystem, but adds a planning abstraction I don't need (the LLM picks tool order via function calling, no separate planner required) and has a smaller community.

## What I get with direct SDK

- Function calling and structured outputs are first-class in the SDK now
- Every LLM call is visible; cost and latency are predictable
- Datadog APM sees clean spans because we own them
- Tests are simple: mock the SDK client, exercise planning and dispatch
- New engineer can read the entire agent in 20 minutes

## What I'd give up if I needed a framework

Checkpointing/resume (runs are short, re-running on crash is cheap, don't need it). Multi-provider abstraction (we have one provider, don't need it). Dynamic tool composition (three static tools, don't need it).

## Revisit threshold

When the agent grows past ~10 tools or branches into a substantially more complex planner. Setting a complexity threshold is the right defense against framework drift: if I'm tempted to write a custom planner, *that's* the moment to reach for a framework, not before.

Related: ADR-002, ADR-003, ADR-009.
