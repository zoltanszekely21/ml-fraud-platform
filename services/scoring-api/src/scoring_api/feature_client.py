"""gRPC client for the online feature service."""
from __future__ import annotations
import grpc
import structlog

log = structlog.get_logger()


class FeatureServiceClient:
    def __init__(self, addr: str):
        self.addr = addr
        self._channel = grpc.aio.insecure_channel(addr)

    async def get_features(self, customer_id: str, merchant_id: str) -> list[float]:
        # In a real implementation, this would call the generated gRPC stub.
        # Returning a fixed-size vector for the skeleton.
        return [0.0] * 30
