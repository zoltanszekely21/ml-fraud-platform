# PII handling

## What counts as PII on this platform

Per GDPR and the internal data classification policy:

| Field | Classification | Where it appears |
|---|---|---|
| Customer name | PII | Postgres `customers` |
| Email | PII | Postgres `customers`, investigation reports |
| Phone | PII | Postgres `customers` |
| Customer ID (internal) | Pseudonymous identifier | Everywhere |
| Card last 4 | Not PII (per applicable definitions) | Transactions, Event Hubs payloads |
| Card BIN | Not PII | Transactions |
| Full PAN | Restricted, never on this platform | Never stored or transmitted |
| Geolocation (lat/long) | PII (high precision); not PII (city level) | Reduced to city granularity for ML |
| IP address | PII (under GDPR strict reading) | Logged at ingress only; not stored long-term |
| Behavioral patterns | Pseudonymous (derived from PII) | Features, model inputs |

## Data flow with PII

```
                            ┌─────────────────────────────────┐
                            │ Postgres (PII present, encrypted CMK)
                            └────────┬────────────────────────┘
                                     │
                ┌────────────────────┼────────────────────────┐
                │                    │                        │
                ▼                    ▼                        ▼
   feature-service           investigation-agent       audit blob
   (no PII; features only)   (PII transient in memory) (PII present;
                             (redacted at LLM boundary) immutable, CMK)
                                     │
                                     ▼
                            Azure OpenAI
                            (tokens only, no raw PII)
```

## The PII boundary in detail

The investigation agent is the only component that handles raw PII for active processing. The boundary discipline:

### Inbound (PII enters the agent)

1. `TransactionFlagged` event arrives with `customer_id` only (no PII)
2. Agent fetches customer history from Postgres, this returns PII fields
3. Agent fetches related transactions, these contain merchant info, no customer PII beyond the customer_id

### Redaction (PII never leaves the agent in raw form)

4. A `PIIRedactor` instance is created with a per-investigation salt
5. Every PII field is replaced with a token: `EMAIL_<hash[:4]>`, `PHONE_<hash[:4]>`, `CUSTOMER_<hash[:4]>`, etc.
6. The mapping `token → original` lives in process memory for the duration of the investigation
7. The redacted version of the data is what enters the LLM prompt

### LLM interaction (no raw PII crosses this boundary)

8. Prompt is sent to Azure OpenAI; contains only tokens for PII fields
9. LLM response references the same tokens
10. Tool calls from within the agent execute using the original IDs (resolved internally from tokens), not the tokens, so the LLM cannot, for example, ask the tool for arbitrary customer IDs by inventing a token

### Rehydration (PII reappears only for the persisted report)

11. LLM produces a structured `InvestigationReport` referring to tokens
12. After Pydantic validation, the redactor's `rehydrate()` walks the report and replaces tokens with originals
13. The rehydrated report is persisted to Postgres
14. The redactor instance is discarded, the mapping table is gone

### What we log vs. don't

- **Logged with PII:** Postgres queries (the application audit log captures `customer_id` and what was queried)
- **Logged WITHOUT PII:** Every LLM call's metadata, model, token counts, latency, cost, the set of tokens that appeared in the prompt
- **Never logged:** The actual prompt text, the LLM response text, the redaction mapping

## Why reversible tokens, not anonymisation

Anonymisation (e.g. always-the-same hash for the same email) is technically simpler but enables the LLM provider to correlate across requests if logs are inspected. Reversible per-request salting prevents this.

Anonymisation also doesn't help the SOC reviewer, they need the real customer ID to act on the report. The "reversible tokens, rehydrated at the boundary" approach gives both privacy at the LLM boundary and traceability for the reviewer.

## Right-to-be-forgotten (GDPR Art. 17)

When a customer requests deletion:

1. The customer record is anonymized in `customers` (name, email, phone fields nulled; `customer_id` retained because deletion would orphan transactional records)
2. Investigation reports referencing this customer are anonymized: the rehydrated PII is re-tokenized with a fixed null marker
3. Audit blobs cannot be deleted (regulatory retention requirement, 7 years) but the customer's records there are marked with a "deletion requested" flag for forensic purposes
4. Embedding rows in vector indexes (if any contained customer-specific text) are deleted

The procedure is implemented in `services/admin/gdpr_deletion.py` (not in scope of this reference architecture, sketched for completeness).

## Data residency

All Azure resources are pinned to a single region (default: `westeurope`). The Azure OpenAI resource is in the same region. No data crosses regional boundaries except:

- Geo-replication of Blob (RA-GZRS) for DR; the secondary is in the paired region
- Cross-region backups of Postgres (encrypted with CMK; the key is region-pinned, so the secondary backup is unusable without the key being recreated in the secondary region, which is part of the DR runbook)
