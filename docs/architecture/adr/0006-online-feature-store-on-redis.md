# 6. Online feature store on Azure Cache for Redis

The scoring service has 10ms of latency budget for feature lookups inside a 100ms p99 SLO. The online store has to deliver.

Options:
- Feast with a Redis backend
- Azure ML managed feature store
- Redis directly with our own client library

Going direct.

## Argument

Feast is a great fit for some shapes of platform. For ours:

- The Feast feature server adds a hop and overhead we can't afford. The "look up a hash from Redis" task doesn't need a network-attached SDK in front of it.
- Feast registry as a second source of truth (alongside training pipeline code) is operational toil
- Feast's streaming materialization is still maturing as of when I evaluated (early 2026); our transaction-derived features need it

Azure ML feature store: I haven't been able to find sub-10ms p99 documented anywhere, and I'm not betting a latency SLO on an under-specified component.

Direct Redis: predictable sub-millisecond p50, low single-digit ms p99 from inside the cluster with VNet integration. Simple data model (`feature_view:entity_id:feature_set_version` → MessagePack-encoded vector). I already operate Redis on the sibling platforms.

## What we own

Feature definitions are a single Python module that both training jobs and the feature service import. Versioning is enforced (the `feature_set_version` is part of the cache key). A pre-commit hook detects schema changes and requires the version bump.

This is more code we own. ~300 lines for the client library. Worth it for the latency profile and the operational simplicity.

## What we give up

- No SDK abstraction for engineers writing feature lookups; they use our small library
- No shared feature discoverability across teams. Not currently a problem at this scope; the first thing to revisit if the platform grows to 5+ models with overlapping feature usage.

## Revisit

When the platform has 5+ models sharing features, or when Feast closes the streaming and latency gaps without forcing us into its registry model.
