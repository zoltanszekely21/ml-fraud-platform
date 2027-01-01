"""Load and serve the LightGBM model from MLflow."""
from __future__ import annotations
import asyncio
import os
from typing import Any

import mlflow.pyfunc
import structlog

log = structlog.get_logger()


class ModelLoader:
    def __init__(self, uri: str):
        self.uri = uri
        self._model: Any | None = None
        self._version: str = "unknown"

    @property
    def is_loaded(self) -> bool:
        return self._model is not None

    @property
    def version(self) -> str:
        return self._version

    async def load(self) -> None:
        loop = asyncio.get_event_loop()
        self._model = await loop.run_in_executor(None, mlflow.pyfunc.load_model, self.uri)
        self._version = os.getenv("MODEL_VERSION", "production-latest")
        log.info("model.loaded", uri=self.uri, version=self._version)

    def predict(self, features: list[float]) -> float:
        if not self._model:
            raise RuntimeError("model not loaded")
        return float(self._model.predict([features])[0])
