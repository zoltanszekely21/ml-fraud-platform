"""Agent runtime.

Three-step loop: plan → execute tools → synthesize structured output.
Bounded turns. PII redaction at the LLM boundary (see redactor.py).

I deliberately kept this in plain Python. See ADR-007 for why I'm not
using LangGraph/LangChain.
"""
from __future__ import annotations
import asyncio
from typing import Any

from pydantic import BaseModel, Field


# Hard cap on agent turns. In practice we complete in 2-3 turns.
# If we hit this, something's wrong with the prompt or the tools.
MAX_TURNS = 5


class CustomerContext(BaseModel):
    customer_token: str
    tenure_days: int
    txn_count_30d: int
    avg_amount_30d: float


class TransactionAnalysis(BaseModel):
    deviation_from_typical: str
    notable_signals: list[str]


class RelatedTransaction(BaseModel):
    txn_id: str
    amount: float
    timestamp: str
    same_merchant: bool


class PolicyCitation(BaseModel):
    policy_id: str
    section: str
    excerpt: str


class RecommendedAction(BaseModel):
    action: str
    rationale: str


class InvestigationReport(BaseModel):
    """The structured output the LLM must produce.

    Note: confidence field is the LLM's confidence. NOT a fraud probability.
    The agent does not make fraud determinations. See ADR-003.
    """
    transaction_id: str
    customer_context: CustomerContext
    transaction_analysis: TransactionAnalysis
    related_transactions: list[RelatedTransaction]
    applicable_policies: list[PolicyCitation]
    recommended_actions: list[RecommendedAction]
    confidence: str = Field(..., pattern="^(low|medium|high)$")
    redaction_tokens_used: list[str]


async def investigate(event: dict[str, Any]) -> InvestigationReport:
    """Process a flagged transaction event into a structured report.

    Real implementation:
      1. Build redactor + initial context
      2. Loop up to MAX_TURNS calling Azure OpenAI with tools
      3. Validate structured output (Pydantic)
      4. Rehydrate PII
      5. Return report

    Not implementing the full loop here, this is a reference architecture
    skeleton, and the LLM SDK calls aren't testable in this repo.
    See agent_runtime.py for the wiring once that lands (PLAT-432).
    """
    raise NotImplementedError("agent runtime, see agent_runtime.py (WIP)")
