# Lab 11 — Retrieval-Augmented Generation (BYO-key)

**Course:** DSBA 6910 · **Week 11 (AI unit)** · **CLO 5** · **DEA-C01:** D1 (1.2.10), D3 (3.1.6)
**Estimated time:** 40–60 min · **Cost:** a few cents of your own LLM API usage; retrieval is free
**Prerequisite:** Lab 10 complete (`trips.faiss` + `trips_meta.json`).

> ⚠️ **Different from the CLI labs.** Amazon **Bedrock is DENIED** in the Learner Lab, so generation uses **your own external LLM API key** (Anthropic or OpenAI free/credit tier). Retrieval uses the open-source FAISS index from Lab 10. Runs in a **notebook**, not the AWS-CLI harness; the self-check is `check.py`. *(Instructor note: authored but not executed in the build session — the retrieval half runs with no key; the generation half needs a student key. Validate once in your environment.)*

## The situation — Answers, with receipts

Support leadership wants a question-answering tool over the same notes. Legal's condition: it must cite the records it used, and it must decline rather than guess when the retrieved records do not support an answer.

**Done when:** answers are grounded in retrieved records, the sources are shown, and an unanswerable question produces a refusal instead of an invention.

## Learning objectives

1. Explain **retrieval-augmented generation (RAG)**: retrieve relevant context, then generate grounded answers.
2. Wire a vector **retriever** (Lab 10 FAISS) to an **LLM**.
3. Ground a prompt in retrieved context to reduce hallucination.
4. Reason about the **cost, latency, privacy, and governance** of LLMs in a data pipeline.

Produces **Pipeline Milestone M9** — a GenAI capability over your data.

## Background

An LLM alone doesn't know *your* data and will confabulate. **RAG** fixes this: embed the question, **retrieve** the most similar records from your vector store, stuff them into the prompt as context, and ask the LLM to answer **only from that context**. This is the dominant pattern for grounding LLMs on private/enterprise data — and on AWS, **Bedrock Knowledge Bases** is the managed version of exactly this loop (covered by instructor demo since Bedrock is blocked here).

## Setup

```bash
pip install sentence-transformers faiss-cpu anthropic     # or: openai
export ANTHROPIC_API_KEY=sk-ant-...        # your own key (free/credit tier is fine)
# ensure Lab 10's trips.faiss + trips_meta.json are in this directory
```

## Steps

**1. Read** `src/rag.py` — note the two halves: `retrieve()` (vector search, no LLM) and `answer()` (LLM call grounded in retrieved context).

**2. Retrieve only** (no key needed) — confirm the right trips come back:
```python
from src.rag import retrieve
[r["zone"] for r in retrieve("airport with luggage")]
```

**3. Full RAG** (uses your key):
```bash
python src/rag.py "Which trips involved the airport, and what were they like?"
```

**4. Test grounding:** ask something the data can't answer (e.g., *"What was the weather?"*). A well-grounded prompt makes the model say it doesn't know — verify yours does. If it hallucinates, tighten the instruction in `build_prompt()`.

**5. Governance reflection (in notes):** list what you would **never** send to an external LLM from a real pipeline (PII, secrets) and how you'd enforce that (masking — Lab 14 — before the context is built).

**6. Retrieval-quality experiment (required).** Vary `k` (1, 3, 5) in `retrieve()` and observe how the answer changes. Then set `k` deliberately too high so an irrelevant trip enters the context — show how it corrupts the answer. Write up which lever you'd tune first (k, a similarity threshold, better embeddings, or chunking).

**7. Guardrail evaluation (required).** Build a tiny eval: 3 answerable questions + 2 unanswerable ones. For each, record whether the model answered from context or correctly said "I don't know." Report your grounded-accuracy (how often it stayed honest). Tighten `build_prompt()` until the unanswerable ones are refused.

### Swapping providers
To use OpenAI instead, replace the `anthropic` block in `answer()` with the OpenAI SDK and set `OPENAI_API_KEY`. The retrieval half is unchanged.

## Your call

**Set your own refusal threshold** — the similarity below which the system declines rather than answers. Then find a question that should be refused and confirm it is.

Record your decision and reasoning in your capstone notes — the architecture-decision report is built from these.

## Self-check ✅

```bash
python check.py
```
Expected: retrieval checks **PASS** (`RESULT: GREEN`); the LLM-generation check runs only if `ANTHROPIC_API_KEY` is set (otherwise **SKIP**).

## Cleanup & cost ⚠️

No cloud resources are created. **You are billed by your LLM provider** per token — keep prompts small and don't loop needlessly. Never commit your API key.

## Submit

Submit `python check.py` output plus one grounded answer and one "I don't know" answer, showing your prompt kept the model honest.

> **Reflection (graded):** Your retriever returned 3 trips. If it had returned an irrelevant trip, how would that corrupt the answer — and name two retrieval-quality levers (k, similarity threshold, better embeddings, chunking) you'd tune first.
