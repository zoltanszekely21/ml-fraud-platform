"""End-to-end tests for /v1/score. Skipped in CI because they need a
running feature-service. Run locally with:

    docker-compose -f docker-compose.test.yml up -d
    pytest tests/test_score_endpoint.py
"""
import pytest

# TODO: containerize feature-service + redis for CI. PLAT-388.

pytestmark = pytest.mark.skip(reason="needs feature-service + redis, see PLAT-388")


@pytest.mark.asyncio
async def test_score_approve():
    # placeholder, see docstring above
    pass


@pytest.mark.asyncio
async def test_score_review_above_threshold():
    pass


@pytest.mark.asyncio
async def test_score_decline_above_decline_threshold():
    pass
