"""Schema-level tests for scoring API request/response."""
from scoring_api.main import TransactionRequest, TransactionResponse


def test_transaction_request_valid():
    req = TransactionRequest(
        transaction_id="t1",
        customer_id="c1",
        amount=42.0,
        currency="EUR",
        merchant_id="m1",
        timestamp="2026-05-21T10:00:00Z",
    )
    assert req.transaction_id == "t1"


def test_transaction_response_score_range():
    resp = TransactionResponse(
        transaction_id="t1",
        score=0.5,
        decision="approve",
        model_version="v1",
        prediction_id="p1",
    )
    assert 0.0 <= resp.score <= 1.0
