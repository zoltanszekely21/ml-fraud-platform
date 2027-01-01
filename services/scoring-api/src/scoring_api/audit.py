"""Audit writer, fire-and-forget Blob append for every scored transaction."""
from __future__ import annotations
import asyncio
import json
import os
from typing import Any

import structlog
from azure.identity.aio import DefaultAzureCredential
from azure.storage.blob.aio import BlobServiceClient

log = structlog.get_logger()


class AuditWriter:
    def __init__(self):
        self._account_url = os.environ.get("AUDIT_STORAGE_ACCOUNT_URL", "")
        self._container = os.environ.get("AUDIT_CONTAINER", "audit")
        self._credential: DefaultAzureCredential | None = None
        self._client: BlobServiceClient | None = None

    async def write(
        self, req: Any, features: list[float], score: float, model_version: str, prediction_id: str
    ) -> None:
        try:
            payload = {
                "transaction_id": req.transaction_id,
                "customer_id": req.customer_id,
                "score": score,
                "model_version": model_version,
                "prediction_id": prediction_id,
                "features": features,
                "amount": req.amount,
                "currency": req.currency,
                "merchant_id": req.merchant_id,
                "timestamp": req.timestamp,
            }
            # In a real implementation: append to a daily blob with prediction_id key.
            log.debug("audit.write", prediction_id=prediction_id)
            await asyncio.sleep(0)  # placeholder
        except Exception as e:
            log.warning("audit.failure", error=str(e))
