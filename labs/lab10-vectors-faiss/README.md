# Lab 10 — Vectors & Embeddings (Vector Store)

**Course:** DSBA 6910 · **Week 10 (AI unit)** · **CLO 5** · **DEA-C01:** D2 (2.1.3, 2.1.8, 2.4.6)
**Estimated time:** 40–60 min · **Cost:** $0 — open-source models, runs on your machine
**Prerequisite:** Lab 1 (raw CSV in your data lake).

> ⚠️ **Different from the CLI labs.** Amazon **Bedrock and OpenSearch are DENIED** in the Learner Lab, so this course's AI unit is **BYO-key + open-source** and runs in a **notebook** (a SageMaker notebook, Google Colab, or your laptop) — not through the AWS-CLI harness. The self-check here is a **Python** script (`check.py`), not `test.sh`. *(Instructor note: unlike Labs 1–9/12–14, this lab was authored but not executed against the live Learner Lab in the build session — run `check.py` once in your chosen notebook environment to confirm.)*

## The situation — Search that understands meaning

Support wants to find past events similar to the one in front of them — 'the connector fault ones', 'the ones where the customer was not there'. Keyword search misses these because operators phrase the same problem differently every time.

**Done when:** the free-text column is searchable by meaning rather than exact words, and you can say at what scale your index choice stops being the right one.

## Learning objectives

1. Explain embeddings and semantic (vector) similarity search.
2. Generate embeddings with an **open-source model** (sentence-transformers).
3. Build and query a **FAISS** vector index (exact search; contrast with HNSW/IVF approximate indexes).
4. Persist the index for retrieval-augmented generation (Lab 11).

Produces **Pipeline Milestone M8** — a vector layer over your data.

## Background

An **embedding** maps text to a vector such that similar meanings land near each other. **Vector search** finds nearest neighbors to a query embedding — powering semantic search and RAG. Production stores use **approximate** indexes (**HNSW**, **IVF**) to scale to billions of vectors; here we use FAISS **`IndexFlatIP`** (exact) because our data is tiny and exactness makes the concept clear. On AWS you'd host vectors in **OpenSearch**, **Aurora PostgreSQL + pgvector**, or **MemoryDB** — the *concepts* are identical; only the store changes.

## Setup

In your notebook environment:
```bash
pip install sentence-transformers faiss-cpu
aws s3 cp "s3://dsba6910-<your-id>-datalake/raw/events/trips_sample.csv" trips_sample.csv
```

## Steps

**1. Read** `src/build_vectors.py` — follow the 5 stages (load text → embed → index → persist → query).

**2. Build the vector store:**
```bash
python src/build_vectors.py
```
Observe the nearest-neighbor results for *"airport trip with luggage"* — the match is semantic, not keyword.

**3. Experiment:** change the query string to something not in the notes verbatim (e.g., *"quiet ride"*) and confirm it still finds the sensible trip. That's the power of embeddings over `LIKE '%...%'`.

**4. (Advanced, optional)** On AWS proper, load these vectors into **Aurora PostgreSQL + pgvector** (RDS is available in the Learner Lab, though provisioning time/limits vary) and run `<->` similarity queries in SQL. Compare the developer experience to FAISS.

**5. Approximate vs exact (required).** Add an **approximate** index and compare it to the exact one:
```python
import faiss
hnsw = faiss.IndexHNSWFlat(emb.shape[1], 32)   # 32 = neighbors per node
hnsw.add(emb)
faiss.write_index(hnsw, "trips_hnsw.faiss")
# same query on both indexes — do the top-3 neighbors match?
```
Write down: for 12 vectors do the results differ? At what dataset size would you *expect* HNSW to diverge from exact, and why would you accept that?

**6. Metadata filtering (required).** Real vector search filters by structured fields too. Restrict your similarity search to trips where `category == 'card'` (filter the candidate rows before/after the vector search) and confirm the neighbors change.

## Your call

**Decide what text you actually embed.** The raw note alone, or the note plus its zone and category? Each choice changes what 'similar' means, and one of them lets you filter as well as rank.

Record your decision and reasoning in your capstone notes — the architecture-decision report is built from these.

## Self-check ✅

```bash
python check.py
```
Expected final line: `RESULT: GREEN` (index built, 12 vectors, query returns valid neighbors). Extend `check.py` to also assert `trips_hnsw.faiss` exists.

## Cleanup

Just delete the local files (`trips.faiss`, `trips_meta.json`) — no cloud resources are created. Keep them if you're continuing to Lab 11.

## Submit

Submit your `python check.py` output (**RESULT: GREEN**) and the nearest-neighbor results for two different query strings.

> **Reflection (graded):** We used exact search (`IndexFlatIP`). At roughly what scale would you switch to an approximate index (HNSW/IVF), and what do you trade away when you do?
