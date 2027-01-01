"""Investigation agent, Event Hubs consumer + LLM-based report drafter.

Bounded-turn agent with three read-only tools: get_customer_history,
get_related_transactions, search_policies. PII is redacted before the LLM
boundary and rehydrated only into the persisted report.
"""
from __future__ import annotations
import asyncio
import os

import structlog
log = structlog.get_logger()


async def main():
    log.info("investigation_agent.start")
    # Real impl: Event Hubs consumer client, message loop calling agent.investigate()
    while True:
        await asyncio.sleep(60)


if __name__ == "__main__":
    asyncio.run(main())
