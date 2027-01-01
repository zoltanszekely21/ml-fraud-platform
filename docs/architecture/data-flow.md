# Data flow

This doc describes the four end-to-end flows that matter most:

1. Online scoring (sync, sub-100ms p99)
2. Investigation (async, best-effort within 60s)
3. Training (drift-triggered or scheduled)
4. Model deployment (blue/green via KServe)

For each flow: the sequence, the latency budget where relevant, the failure modes, and the observability touchpoints.

## Flow 1: Online scoring

### Sequence

```
client ──► scoring-api ──► feature-service ──► Redis
                       │                    └► Postgres (fallback for cold)
                       ├► model inference (in-process)
                       ├► audit blob write (async, fire-and-forget)
                       ├► Event Hubs publish (if flagged)
                       └► response
```

Detailed steps:

1. **Caller POST** `/score` to `scoring-api` with a `TransactionRequest` body
2. **scoring-api** validates the request schema (Pydantic), reject malformed early
3. **scoring-api** calls `feature-service` over gRPC for the feature vector keyed by `(customer_id, merchant_id)`
4. **feature-service** performs a single Redis MGET for the feature keys; cache hit returns immediately
5. **feature-service** on cache miss falls back to a Postgres read for the cold features; the result is written back to Redis with a 1-hour TTL
6. **scoring-api** runs LightGBM inference on the feature vector (in-process, no network hop)
7. **scoring-api** spawns a fire-and-forget task to write the audit blob (request, features, prediction, model version, trace ID)
8. **scoring-api** if `score >= human_review_threshold`, publishes a `TransactionFlagged` event to Event Hubs `transactions.flagged`
9. **scoring-api** returns the response

### Latency budget (target p99 < 100ms)

| Step | Budget |
|---|---|
| Network ingress + TLS termination | 10ms |
| Request validation | <1ms |
| Feature service call (Redis hit) | 8ms |
| Model inference (LightGBM, ~30 features) | 5ms |
| Audit blob write | non-blocking (fire-and-forget) |
| Event Hubs publish (only if flagged, ~2-5% of traffic) | 5ms when it happens |
| Response serialization + egress | 5ms |
| **Total budget** | ~30ms typical, ~80ms with Postgres fallback |
| **Headroom for tail** | ~20ms |

### Failure modes

| Failure | Behavior |
|---|---|
| feature-service unavailable | scoring-api fails open with a default high-risk score (configurable per environment); incident page fires |
| Redis unavailable, Postgres fallback succeeds | Soft failure, latency increases, request succeeds, drift metric `online_store_fallback_rate` increases |
| Both Redis and Postgres unavailable | Same as feature-service unavailable |
| Model load failure on startup | Pod fails liveness; KServe routes to the previous revision |
| Audit blob write failure | Non-blocking, logged as a warning, doesn't affect response |
| Event Hubs publish failure | Buffered in an in-memory queue with bounded size; if buffer fills, oldest events are dropped and `flagged_event_publish_drop` metric increases |

### Observability

- **APM trace** from scoring-api with child spans for feature-service, model inference, audit write, event publish
- **Metrics:** request count, p50/p95/p99 latency, error rate, score distribution histogram, flagged-rate, model version tag on every metric
- **Logs:** structured JSON with trace ID, customer ID (hashed), score, decision; no PII

## Flow 2: Investigation

### Sequence

```
Event Hubs ──► investigation-agent ──┬► Postgres (customer history, related txns)
                                     ├► PII redactor
                                     ├► Azure AI Search (policy retrieval)
                                     ├► Azure OpenAI (structured output)
                                     ├► PII rehydrator
                                     └► Postgres (investigation report)
```

Detailed steps:

1. **investigation-agent** consumes `TransactionFlagged` event from Event Hubs `transactions.flagged`
2. Agent **plans** the tool sequence (typically all three tools; LLM function-calling determines the order)
3. Agent **executes tool calls** in parallel where independent:
   - `get_customer_history(customer_id)`, Postgres query, returns ~30 day summary
   - `get_related_transactions(customer_id, window_days=7)`, Postgres query
   - `search_policies(query)`, hybrid search against Azure AI Search
4. Agent **redacts PII** in tool outputs using the per-investigation tokenization scheme (see ADR-009)
5. Agent calls **Azure OpenAI** with structured output schema (Pydantic model for `InvestigationReport`)
6. Agent **rehydrates PII** in the report using the per-investigation mapping
7. Agent **persists** the rehydrated report to Postgres
8. Agent **acks** the Event Hubs message

### Latency target

- p50: ~15s
- p99: ~60s
- Tail beyond 5 min: Azure OpenAI throttling or upstream incident; alert fires

### Failure modes

| Failure | Behavior |
|---|---|
| Tool call (Postgres) fails | Retry with exponential backoff; if persistent, agent produces partial report with explicit "data unavailable" markers |
| Azure AI Search unavailable | Skip policy retrieval; report is marked "policy section unavailable" |
| Azure OpenAI throttle | Retry with exponential backoff (SDK-native); if still failing after 5min, message goes to DLQ |
| Azure OpenAI returns malformed structured output | Retry once with corrective context; if still failing, log and DLQ |
| Token hallucination (LLM uses a token not in the mapping) | Retry with explicit error context; if persistent, DLQ |
| PII redactor finds previously-unseen field type | Configurable: fail safe (drop event to DLQ) or fail open (proceed without redaction, only acceptable in dev) |

### Observability

- **APM trace** spanning from Event Hubs consumer through every tool call and the LLM call
- **Metrics:** investigation duration p50/p95/p99, LLM token usage per investigation, cost per investigation, tool call latency per tool, DLQ rate, retry rate
- **Logs:** structured JSON with investigation ID, trace ID, no PII (tokens only)

## Flow 3: Training

### Sequence

```
drift-monitor ──► Service Bus ──► training-orchestrator ──► Argo Workflow
                                                              ├► data extraction (Postgres)
                                                              ├► feature engineering
                                                              ├► hyperparameter search (Optuna)
                                                              ├► training
                                                              ├► evaluation
                                                              └► MLflow registration

model-promoter ──► champion/challenger eval ──► MLflow promotion (or rejection log)
```

### Triggers

- **Drift event**, `drift-monitor` CronJob detects PSI breach, publishes `DriftDetected` to Service Bus
- **Schedule**, weekly minimum cadence even without drift signal
- **Manual**, engineer triggers via `argo submit` for ad-hoc retrains

### Workflow steps

1. **Data extraction**, query Postgres for transactions in the training window (default: last 90 days), with labels (fraud confirmed/cleared) joined from the labeling system
2. **Feature engineering**, apply the same feature definitions used by the online path (shared Python module)
3. **Hyperparameter search**, Optuna with TPE sampler, 30 trials, parallel via Argo's `withParam` fan-out
4. **Training**, final model trained on best hyperparameters with full training set
5. **Evaluation**, held-out window (last 7 days, never seen during training); metrics computed: AUC-PR, precision at fixed recall, lift at top decile, calibration error
6. **MLflow registration**, model logged with all metrics, hyperparameters, training data hash, code commit SHA, dataset version
7. **Promotion handoff**, workflow tags the new run as a candidate; `model-promoter` picks it up

### Failure modes

| Failure | Behavior |
|---|---|
| Data extraction fails | Workflow fails; alert fires; no model change |
| Training fails (numerical, OOM) | Workflow fails; investigation needed |
| Candidate doesn't beat champion | `model-promoter` rejects with a logged reason; no rollout |
| Evaluation reveals calibration regression | Auto-rejected even if AUC-PR improved |

## Flow 4: Model deployment

### Sequence

```
model-promoter ──► MLflow registry (stage = Production) ──► GitOps reconciler ──► KServe InferenceService update
                                                                                    └► canary rollout
                                                                                         ├► 10% traffic to new
                                                                                         ├► metrics watch
                                                                                         └► full cutover OR rollback
```

### Steps

1. **model-promoter** transitions the candidate to `Production` stage in MLflow
2. **GitOps reconciler** (Argo CD or Flux) detects the registry change, updates the `InferenceService` manifest's `predictor.model.storageUri` field, commits to the platform Git repo
3. KServe reconciles, creates a new revision pointing at the new model
4. KServe routes 10% of traffic to the new revision (configurable)
5. **Watcher** monitors the new revision's metrics for 30 minutes: error rate, p99 latency, score distribution drift relative to the previous revision
6. If all metrics within bounds, traffic shifts to 100% on the new revision; old revision drained then scaled to zero
7. If any metric breaches, KServe routes 100% back to the previous revision; an incident is declared

### Failure modes

| Failure | Behavior |
|---|---|
| New revision fails to start (image pull, model download) | KServe keeps the old revision; alert fires |
| New revision starts but health checks fail | KServe keeps the old revision; alert fires |
| New revision starts but canary metrics breach | Automatic rollback; postmortem triggered |
| Score distribution shifts dramatically | Even if no errors, this is a regression signal, automatic rollback |

### Observability

- **Metrics tagged by model version** so all dashboards naturally split by old/new during canary
- **Specific metric:** `score_distribution_psi_vs_previous_revision`, calculated against a moving baseline of the previous revision's scores from the last hour
- **Audit log** in Postgres of every promotion attempt, success or failure, with the reason
