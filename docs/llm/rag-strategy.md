# RAG strategy for policy retrieval

## What we're retrieving

The investigation agent needs to cite relevant fraud policies and SOPs in its report. The policy corpus is:

- ~200 internal policy documents (typically 500-5000 words each)
- ~50 regulatory references (PCI-DSS, AML guidelines, regional consumer protection)
- ~30 fraud playbook entries (specific patterns and recommended responses)

These documents are stable, they change weekly to monthly, never per-transaction.

## Index design

### Vector index: Azure AI Search

- **Index name:** `policies-v1` (version in the name; index migrations are explicit)
- **Vector field:** 1536-dim embeddings from `text-embedding-3-large`
- **Text field:** Original chunk text, also indexed with BM25 for hybrid retrieval
- **Metadata fields:** `policy_id`, `policy_title`, `section`, `last_updated`, `applies_to` (regions, transaction types, etc.)

### Chunking

- Chunks of ~400 tokens with 50-token overlap
- Chunks split at paragraph boundaries where possible
- Tables and lists kept intact (chunks may be larger than 400 tokens if splitting would break a table)
- Each chunk carries forward the policy's title and section heading in its metadata, so retrieval results can be cited correctly

### Embedding model

`text-embedding-3-large` from Azure OpenAI. Reasons:

- Same provider as the LLM, so latency and cost are predictable
- 1536-dim is enough for this corpus size; the platform doesn't need the higher-dim variant
- Embedding generation is part of the policy index pipeline, not the request path; latency at index time is fine

## Retrieval

Hybrid search: combine vector similarity (top-k by cosine) and BM25 (top-k by lexical). Azure AI Search natively supports this via a single search request.

```python
results = search_client.search(
    search_text=query,           # for BM25
    vector_queries=[VectorizedQuery(vector=embed(query), k=5, fields="content_vector")],
    top=5,
    query_type="semantic",       # also enables semantic reranking
    semantic_configuration_name="policies-semantic",
)
```

Why hybrid:

- Pure vector search misses rare but exact terms (specific policy numbers, regulatory section references)
- Pure BM25 misses paraphrased concepts (a transaction described as "high value" should retrieve policies about "large transactions")
- Semantic reranking (Azure AI Search built-in) re-orders the top results with a cross-encoder, which materially improves precision for the top-3

## Index updates

The policy corpus is updated by a separate ingestion pipeline (out of scope for this platform, typically run by the compliance team).

When the corpus updates:

1. New chunks are embedded and inserted into a *new* index, `policies-v2`
2. The new index is validated against an eval set of golden queries (see `docs/evaluation/llm-eval-strategy.md`)
3. If validation passes, the investigation agent's config is updated to point at the new index
4. Old index is retained for 30 days for rollback

Versioning in the index name prevents in-place migrations from corrupting in-flight queries.

## What we deliberately skipped

### Re-ranking with a custom cross-encoder

Azure AI Search's semantic reranking is good enough for our corpus size and quality requirements. A custom re-ranker would add latency and a model dependency for marginal gain.

### Query rewriting / HyDE

For our agent's query patterns (which are LLM-generated and already articulate), query rewriting and HyDE don't help. They help when the user query is short or vague; ours aren't.

### Multi-step retrieval

We don't do multi-hop retrieval (retrieve, generate follow-up query, retrieve again). The investigation agent's tool-calling pattern naturally handles "I need more context on X" as a separate `search_policies` call with a refined query, so multi-hop is implicit in the agent loop.

### Storing chunks as Azure AI Search documents only

We store the chunks both in Azure AI Search and in Azure Blob (as the canonical source). The Blob copy is the source of truth; the index is rebuildable from it. This is important because indexes have schema constraints that we may want to evolve, and the source-of-truth corpus shouldn't be coupled to the index schema.

## Latency budget

The `search_policies` tool has a budget of 200ms p99. Measured in practice at ~50-150ms p99. The hybrid search + semantic reranking is the dominant cost; the embedding of the query (which the agent must do before calling) is ~50ms p99 from Azure OpenAI's embedding endpoint.

For the agent overall, policy retrieval is 5-10% of total investigation latency. Optimizing it further is not currently worthwhile.
