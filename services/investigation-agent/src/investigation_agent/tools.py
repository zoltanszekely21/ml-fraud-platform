"""Tool implementations for the investigation agent.

All tools are read-only. Each takes a redactor and returns redacted data.
"""
from __future__ import annotations
from typing import Any


async def get_customer_history(customer_id: str, days: int, redactor) -> dict[str, Any]:
    """Postgres lookup; returns redacted aggregate."""
    raise NotImplementedError


async def get_related_transactions(customer_id: str, window_days: int, redactor) -> list[dict]:
    """Postgres lookup; returns up to 50 most recent."""
    raise NotImplementedError


async def search_policies(query: str, top_k: int = 5) -> list[dict]:
    """Hybrid search against Azure AI Search."""
    raise NotImplementedError
