"""Drift monitor, Evidently-based feature & prediction drift.

Run as a CronJob (hourly for prediction drift, daily for feature drift).
Computes PSI/KS, writes Datadog custom metrics, publishes DriftDetected
events to Service Bus on threshold breach, generates HTML reports to Blob.
"""
from __future__ import annotations
import argparse
import structlog

log = structlog.get_logger()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--category", choices=["prediction", "feature"], required=True)
    parser.add_argument("--reference-version", required=True)
    args = parser.parse_args()
    log.info("drift_monitor.start", category=args.category, ref=args.reference_version)
    # Real impl: pull reference + current data, run Evidently, emit metrics + events
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
