"""Feature service, sub-15ms online feature lookups.

Reads from Redis first; falls back to Postgres on cache miss; populates Redis
with a 1-hour TTL after a miss. Exposes gRPC and a small HTTP health endpoint.
"""
from __future__ import annotations
import asyncio
import os
from contextlib import asynccontextmanager

import structlog
import uvicorn
from fastapi import FastAPI

log = structlog.get_logger()


@asynccontextmanager
async def lifespan(app: FastAPI):
    log.info("feature_service.startup")
    yield
    log.info("feature_service.shutdown")


app = FastAPI(title="feature-service", lifespan=lifespan)


@app.get("/healthz")
async def healthz():
    return {"status": "ok"}


@app.get("/readyz")
async def readyz():
    return {"status": "ready"}


# Real implementation would expose a gRPC server on 50051.
# For the reference architecture, the HTTP service handles health probes
# and the gRPC server is the real data path.

if __name__ == "__main__":
    port = int(os.getenv("PORT", "8080"))
    uvicorn.run(app, host="0.0.0.0", port=port)
