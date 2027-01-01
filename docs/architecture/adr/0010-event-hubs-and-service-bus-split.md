# 10. Event Hubs for data, Service Bus for operations

Two categories of events on this platform, served by two different brokers.

**Data events** (high volume, replay capability needed, multiple consumers): Event Hubs.
- `transactions.raw`, `transactions.scored`, `transactions.flagged`

**Operational events** (low volume, competing-consumer pattern, dead-letter support): Service Bus.
- `drift-detected`, `retraining-triggered`, `model-promoted`, `incident-declared`

## Why not just Event Hubs

Operational events benefit from Service Bus's DLQ, scheduled messages, and competing-consumer model. Event Hubs models these but more awkwardly. Operational event consumers are typically singletons (one process listening for drift events to start a workflow). Service Bus's competing-consumer pattern is purpose-built for this; Event Hubs partition-based consumer groups are designed for parallel scale-out, which is the wrong shape.

## Why not just Service Bus

Service Bus isn't built for high-throughput streaming. Transaction event volume (500-3000/sec at production-medium) would push Service Bus to premium-tier configuration at higher cost. And no replay — we want 7-day retention on transaction events for late investigations or analytical replays.

## What it costs

Two brokers to monitor (mitigated: both are Azure-managed). Two SDKs in the codebase (mitigated: small `eventing` package per service wraps both behind a consistent producer interface).

Cross-broker ordering is impossible. Not a problem because data events and operational events have no ordering requirement between them.

## Revisit

If a future requirement needs cross-broker transactionality (it shouldn't — these are operationally separate concerns), or if one broker's pricing model shifts materially.
