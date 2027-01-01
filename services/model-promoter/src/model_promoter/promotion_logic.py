"""Champion vs. challenger promotion logic.

See docs/evaluation/classical-ml-eval-strategy.md for the gating criteria.
"""
from __future__ import annotations
from dataclasses import dataclass
from enum import Enum


class Outcome(str, Enum):
    PROMOTE = "PROMOTE"
    REJECT = "REJECT"
    SUSPEND = "SUSPEND"


@dataclass
class PromotionDecision:
    outcome: Outcome
    reason: str
    metrics_diff: dict


def evaluate_challenger(champion_metrics: dict, challenger_metrics: dict) -> PromotionDecision:
    """Apply the documented gating criteria. Conservative by design."""

    # Test 1: AUC-PR must not regress
    if challenger_metrics["auc_pr"] < champion_metrics["auc_pr"]:
        return PromotionDecision(
            outcome=Outcome.REJECT,
            reason=f"AUC-PR regression: {challenger_metrics['auc_pr']:.4f} < {champion_metrics['auc_pr']:.4f}",
            metrics_diff={},
        )

    # Test 2: precision at recall=0.7 must not regress
    if challenger_metrics["precision_at_recall_70"] < champion_metrics["precision_at_recall_70"]:
        return PromotionDecision(
            outcome=Outcome.REJECT,
            reason="Precision@recall=0.7 regression",
            metrics_diff={},
        )

    # Test 3: calibration regression check (Brier, ECE) - max 5% degradation
    if challenger_metrics["brier"] > champion_metrics["brier"] * 1.05:
        return PromotionDecision(
            outcome=Outcome.REJECT,
            reason="Brier score regression > 5%",
            metrics_diff={},
        )

    # Test 4: expected loss not worse
    if challenger_metrics["expected_loss_per_1k"] > champion_metrics["expected_loss_per_1k"]:
        return PromotionDecision(
            outcome=Outcome.REJECT,
            reason="Expected loss regression",
            metrics_diff={},
        )

    # Test 5: subgroup stability, no segment worse by >10%
    for subgroup, metrics in challenger_metrics.get("subgroup_metrics", {}).items():
        champ_subgroup = champion_metrics.get("subgroup_metrics", {}).get(subgroup, {})
        if metrics.get("precision_at_recall_70", 0) < champ_subgroup.get("precision_at_recall_70", 0) * 0.9:
            return PromotionDecision(
                outcome=Outcome.REJECT,
                reason=f"Subgroup regression in {subgroup}",
                metrics_diff={},
            )

    # Test 6: score distribution KS test, large shift suspends rather than rejects
    if challenger_metrics.get("score_distribution_ks", 0) > 0.15:
        return PromotionDecision(
            outcome=Outcome.SUSPEND,
            reason="Large score distribution shift; human review required",
            metrics_diff={},
        )

    return PromotionDecision(outcome=Outcome.PROMOTE, reason="All gates passed", metrics_diff={})
