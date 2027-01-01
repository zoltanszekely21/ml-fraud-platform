"""Training orchestrator entry point.

Submitted as a long-running pod listening to the `drift-detected` Service Bus
topic. On a drift event, submits an Argo Workflow from the training-pipeline
WorkflowTemplate.
"""
from __future__ import annotations
import asyncio
import os

import structlog
log = structlog.get_logger()


async def main():
    log.info("training_orchestrator.start")
    # Real implementation: subscribe to Service Bus 'drift-detected' topic,
    # submit Argo workflows via the Kubernetes API.
    while True:
        await asyncio.sleep(60)


if __name__ == "__main__":
    asyncio.run(main())
