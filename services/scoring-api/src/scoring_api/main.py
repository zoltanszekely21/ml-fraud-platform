"""scoring-api entry point.

KServe loads this. Hot path = /v1/score, sub-100ms p99.
Health probes on /healthz, /readyz.

Notes:
- Audit write is fire-and-forget. We deliberately don't await it.
  If it fails, the request still returns successfully. See ADR-001.
- Event publish for flagged transactions is also fire-and-forget but
  buffered with bounded queue (see events.py).
"""
from __future__ import annotations
import asyncio
import logging
import os
from contextlib import asynccontextmanager

import structlog
import uvicorn
from fastapi import FastAPI, HTTPException, Request
from pydantic import BaseModel, Field

from scoring_api.feature_client import FeatureServiceClient
from scoring_api.model_loader import ModelLoader
from scoring_api.audit import AuditWriter
from scoring_api.events import FlaggedEventPublisher

log = structlog.get_logger()


class TransactionRequest(BaseModel):
    transaction_id: str = Field(..., description="Globally unique txn ID")
    customer_id: str
    amount: float
    currency: str
    merchant_id: str
    timestamp: str  # ISO 8601

    # TODO(PLAT-422): add merchant_country, customer_country once upstream
    # publishes them. For now we use merchant_id → lookup.


class TransactionResponse(BaseModel):
    transaction_id: str
    score: float = Field(..., ge=0.0, le=1.0)
    decision: str  # approve | review | decline
    model_version: str
    prediction_id: str


# Module-level state. Populated in lifespan. Avoid touching these directly
# outside startup, use the dependency-injection wrappers below (TODO).
_model: ModelLoader
_features: FeatureServiceClient
_audit: AuditWriter
_events: FlaggedEventPublisher

# Thresholds. These get overridden per-env via Helm values.
# Don't change these without coordinating with Risk team.
HUMAN_REVIEW_THRESHOLD = float(os.getenv("HUMAN_REVIEW_THRESHOLD", "0.7"))
DECLINE_THRESHOLD = float(os.getenv("DECLINE_THRESHOLD", "0.95"))


@asynccontextmanager
async def lifespan(app: FastAPI):
    global _model, _features, _audit, _events
    _model = ModelLoader(uri=os.environ["MODEL_URI"])
    await _model.load()
    _features = FeatureServiceClient(addr=os.environ["FEATURE_SERVICE_ADDR"])
    _audit = AuditWriter()
    _events = FlaggedEventPublisher()
    log.info("startup", model_version=_model.version)
    yield
    log.info("shutdown")
    # TODO: graceful drain of in-flight audit + event tasks


app = FastAPI(title="scoring-api", lifespan=lifespan)


@app.get("/healthz")
async def healthz():
    return {"status": "ok"}


@app.get("/readyz")
async def readyz():
    # Be conservative on readiness: only ready when model is loaded.
    # Liveness != readiness; we don't want traffic during initial model download.
    if not (_model and _model.is_loaded):
        return {"status": "starting"}
    return {"status": "ready"}


@app.post("/v1/score", response_model=TransactionResponse)
async def score(req: TransactionRequest, request: Request) -> TransactionResponse:
    trace_id = request.headers.get("x-request-id", req.transaction_id)

    try:
        features = await _features.get_features(req.customer_id, req.merchant_id)
    except Exception as e:
        # FIXME(PLAT-405): right now we fail closed on feature-service unavailable.
        # Should we fail open with a default high-risk score instead?
        # Risk team is debating. Keeping closed until they decide.
        log.error("feature_service_failure", trace_id=trace_id, error=str(e))
        raise HTTPException(status_code=503, detail="feature service unavailable")

    score_value = _model.predict(features)
    decision = (
        "decline" if score_value >= DECLINE_THRESHOLD
        else "review" if score_value >= HUMAN_REVIEW_THRESHOLD
        else "approve"
    )

    prediction_id = f"{req.transaction_id}-{_model.version}"

    # Fire-and-forget audit. If it fails, we don't care for the response.
    asyncio.create_task(
        _audit.write(req, features, score_value, _model.version, prediction_id)
    )

    if decision in ("review", "decline"):
        asyncio.create_task(
            _events.publish_flagged(req, score_value, _model.version)
        )

    return TransactionResponse(
        transaction_id=req.transaction_id,
        score=score_value,
        decision=decision,
        model_version=_model.version,
        prediction_id=prediction_id,
    )


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO)
    # Note: in prod, uvicorn is run with --workers via the container CMD.
    # This invocation is for local dev only.
    uvicorn.run(app, host="0.0.0.0", port=int(os.getenv("PORT", "8080")), log_config=None)
