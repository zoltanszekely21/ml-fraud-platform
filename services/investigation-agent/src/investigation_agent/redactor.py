"""PII redaction with per-investigation reversible tokens.

See docs/security/pii-handling.md and ADR-009.
"""
from __future__ import annotations
import hashlib
import hmac
from typing import Any


class PIIRedactor:
    """Stateful per-investigation redactor.

    For each PII field, returns a stable token within the investigation
    (same input → same token), and stores the mapping in memory for
    rehydration. The mapping is discarded at investigation end.
    """

    def __init__(self, salt: str):
        self._salt = salt.encode()
        self._mapping: dict[str, str] = {}

    def _token(self, prefix: str, value: str) -> str:
        digest = hmac.new(self._salt, value.encode(), hashlib.sha256).hexdigest()[:4].upper()
        token = f"{prefix}_{digest}"
        self._mapping[token] = value
        return token

    def redact_email(self, v: str) -> str:
        return self._token("EMAIL", v)

    def redact_phone(self, v: str) -> str:
        return self._token("PHONE", v)

    def redact_customer_id(self, v: str) -> str:
        return self._token("CUSTOMER", v)

    def rehydrate(self, obj: Any) -> Any:
        """Walk a dict/list/str and replace tokens with original values."""
        if isinstance(obj, str):
            for token, original in self._mapping.items():
                obj = obj.replace(token, original)
            return obj
        if isinstance(obj, dict):
            return {k: self.rehydrate(v) for k, v in obj.items()}
        if isinstance(obj, list):
            return [self.rehydrate(x) for x in obj]
        return obj
