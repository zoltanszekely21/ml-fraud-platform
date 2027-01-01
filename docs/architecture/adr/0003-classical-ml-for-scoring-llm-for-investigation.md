# 3. Classical ML for scoring; LLM only for investigation

There's a temptation right now to put an LLM into every decision path. I want to be clear about why scoring isn't one of them.

Three approaches I considered:

1. LLM as classifier (prompt → fraud probability)
2. LLM-augmented classical (LLM embeddings as features into a tabular model)
3. Pure classical for scoring; LLM downstream for investigation

I went with (3). LightGBM on engineered tabular features for scoring, Azure OpenAI for investigation drafting after a flag.

## Why not LLM-as-classifier

In rough order of importance:

**Latency.** Azure OpenAI median latency for a 200-token completion is in the seconds. p99 is much worse. The scoring SLO is p99 < 100ms at the API edge. There is no version of this that works.

**Cost per decision.** LightGBM prediction is fractions of a cent of CPU. An LLM classification call is $0.001-$0.01 depending on model and tokens. At 1M transactions/day, that's $1k-10k/day in inference cost — roughly an order of magnitude more than the entire rest of the platform combined.

**Calibration.** Fraud needs calibrated probabilities for downstream thresholding (decline above X, review above Y) and expected-loss calculations. LLM probabilities are poorly calibrated, even with chain-of-thought, even on quantitative tasks (Kadavath et al. and follow-ons through 2024-25 show this persists in frontier models). I'd need to calibrate the LLM output post-hoc, at which point I've reintroduced the classical-ML problem with an extra layer.

**Evaluation.** Classical ML has decades of evaluation methodology: AUC-PR, calibration curves, lift charts, cost-sensitive eval. LLM evaluation for classification is comparatively immature and noisy.

**Adversarial surface.** Prompt injection through merchant or transaction-description fields is a real attack vector classical ML doesn't have. Defending against it costs complexity I don't need to pay if the LLM isn't in this path.

## Why not LLM-augmented classical (this one's harder)

The pitch: precompute embeddings of merchant descriptions, feed them as features into the classical model. This is more nuanced and worth taking seriously.

I'm not doing it now, with a clear revisit condition. Reasons:

- Real-time text features still need online LLM calls; back at the latency problem
- Precomputed embeddings are fine for slowly-changing things like the merchant catalog, but most online ML signal in fraud is fresh (last-N-transactions, velocity), not text
- A second model dependency on the scoring path. Versioning, drift, rollback now have to cover both in lockstep
- The published evidence on LLM-embeddings-as-tabular-features for fraud is thin, and our baseline LightGBM already operates in a precision regime where small accuracy gains matter and require careful evaluation

If an offline experiment shows real lift from precomputed merchant embeddings, that's a localized addition — bake the embedding lookup into the feature service. The architecture supports it. It's just not the right place to start.

## Why LLM for investigation works

Latency tolerance (30s for a draft report is fine, the reviewer doesn't decide in 100ms), open-ended synthesis is what LLMs are actually good at, cost scales with flagged volume not full volume, and the reviewer is the safety net.

The "AI" story in this platform is concentrated in the investigation layer, deliberately. Pretending the scoring is "AI-powered" by jamming an LLM in there would be marketing, not engineering.

## Revisit

- If Azure OpenAI (or equivalent) drops below 50ms p99 for the relevant task (nowhere near this in 2026)
- If a specific offline experiment shows meaningful AUC-PR lift from LLM-derived features and the cost works
- If fraud patterns shift to a regime where unstructured context dominates and classical features can't capture the signal — possible long-term, not the case now

Related: ADR-002, ADR-007, ADR-009.
