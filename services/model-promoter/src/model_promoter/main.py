"""Model promoter, listens for new MLflow candidate registrations,
runs champion/challenger evaluation, promotes or rejects.

Driven by a Service Bus subscription on `model-promoted` (we publish to this
topic both on candidate registration and on promotion outcome, the
subscription distinguishes by event type).
"""
from __future__ import annotations
import asyncio

import structlog
log = structlog.get_logger()


async def main():
    log.info("model_promoter.start")
    while True:
        await asyncio.sleep(60)


if __name__ == "__main__":
    asyncio.run(main())
