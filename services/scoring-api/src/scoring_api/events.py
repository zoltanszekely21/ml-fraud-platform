"""Event publisher for the flagged-transactions topic."""
from __future__ import annotations
import asyncio
import json
import os

import structlog
from azure.eventhub.aio import EventHubProducerClient
from azure.eventhub import EventData
from azure.identity.aio import DefaultAzureCredential

log = structlog.get_logger()


class FlaggedEventPublisher:
    def __init__(self):
        self._fqdn = os.environ.get("EVENTHUB_FQDN", "")
        self._hub = os.environ.get("EVENTHUB_NAME", "transactions.flagged")
        self._client: EventHubProducerClient | None = None

    async def publish_flagged(self, req, score: float, model_version: str) -> None:
        try:
            payload = {
                "transaction_id": req.transaction_id,
                "customer_id": req.customer_id,
                "score": score,
                "model_version": model_version,
                "amount": req.amount,
                "currency": req.currency,
                "merchant_id": req.merchant_id,
                "timestamp": req.timestamp,
            }
            log.debug("flagged.publish", transaction_id=req.transaction_id, score=score)
            await asyncio.sleep(0)  # placeholder
        except Exception as e:
            log.warning("flagged.publish.failure", error=str(e))
