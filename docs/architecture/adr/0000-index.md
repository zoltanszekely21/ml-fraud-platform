# Architecture Decision Records

Real decisions I'd defend in a design review. Each one has the why, the alternatives, what I'm giving up, and when to revisit.

I've deliberately let these vary in length and structure. Some decisions warrant 2 pages, some warrant 5 paragraphs. Forcing all of them into the same template is one of the more common signs that a doc set was generated, not written.

| # | Title |
|---|---|
| 1 | [Online scoring on KServe](./0001-online-serving-on-kserve.md) |
| 2 | [Investigation agent is a separate service](./0002-llm-agent-as-separate-service.md) |
| 3 | [Classical ML for scoring; LLM only for investigation](./0003-classical-ml-for-scoring-llm-for-investigation.md) |
| 4 | [MLflow self-hosted on AKS](./0004-self-hosted-mlflow.md) |
| 5 | [Argo Workflows for training orchestration](./0005-argo-workflows-for-training.md) |
| 6 | [Online feature store on Azure Cache for Redis](./0006-online-feature-store-on-redis.md) |
| 7 | [No agent framework](./0007-no-agent-framework.md) |
| 8 | [Evidently AI for drift detection](./0008-drift-detection-with-evidently.md) |
| 9 | [PII redaction at the LLM boundary](./0009-pii-redaction-at-llm-boundary.md) |
| 10 | [Event Hubs for data events, Service Bus for operational events](./0010-event-hubs-and-service-bus-split.md) |

If you're reading these as part of an interview review: ADR-003 and ADR-009 are the two that I think are the most defensible. ADR-006 (rolling the online store myself) is the one most likely to attract pushback, and I welcome it.
