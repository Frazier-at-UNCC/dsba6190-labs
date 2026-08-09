# Capstone Grading Rubric

Two rubrics: the **Project** (100 pts → 30% of the course grade) and the **Presentation & Defense** (→ 5%). The five project criteria are the same ones every weekly lab used, now applied to the whole system.

## Project rubric (100 pts)

### 1. Pipeline completeness & correctness — 25 pts
Does the end-to-end pipeline exist and work? Anchored by `capstone/check.sh`.

| Band | Points | Description |
|---|---|---|
| Exemplary | 22–25 | `check.sh` fully green; all 13 required capabilities present and working; AI (Labs 10–11) `check.py` green; pipeline rebuilds from an empty emulator using only the repo. |
| Proficient | 18–21 | `check.sh` green or 1–2 minor gaps; pipeline runs end to end with minor manual steps. |
| Developing | 10–17 | Several capabilities missing or broken; pipeline partially works. |
| Beginning | 0–9 | Major pieces absent; does not run end to end. |

### 1b. Data quality & correctness of the numbers — 15 pts
The source extract carries duplicate ids, null zones, unparseable timestamps,
negative amounts, and a late-arriving category. A pipeline that produces
confident wrong numbers is worse than one that fails loudly.

| Band | Points | Description |
|---|---|---|
| Exemplary | 14–15 | Every defect class handled by an explicit, defended policy (drop / correct / quarantine); fact grain enforced and asserted; row counts reconcile to the manifest; the late-arriving category flows through without hand-editing. |
| Proficient | 11–13 | All defects handled; policy stated but thinly justified; counts reconcile. |
| Developing | 6–10 | Some defects handled, others silently pass into curated output; counts do not reconcile and the student cannot say why. |
| Beginning | 0–5 | Defects ignored; duplicate ids inflate measures; no awareness the data is dirty. |

### 2. Architecture & service selection — 18 pts
Are the service choices appropriate and **justified**, given the environment's constraints and the Well-Architected Analytics Lens?

| Band | Points | Description |
|---|---|---|
| Exemplary | 16–18 | Every major choice justified with trade-offs; correct use of verified substitutes (Athena modeling, Step Functions, BYO-key RAG); clean zone/lakehouse design. |
| Proficient | 13–15 | Sound choices, mostly justified; minor mismatches. |
| Developing | 7–12 | Choices work but weakly justified or sometimes inappropriate. |
| Beginning | 0–6 | Poor/unjustified choices; misunderstands service roles. |

### 3. Cost & performance optimization — 12 pts
At least **one measured** optimization with before/after evidence from your own
pipeline. At a million rows these are measurements, not estimates.

| Band | Points | Description |
|---|---|---|
| Exemplary | 11–12 | ≥1 measured optimization with clear numbers (e.g., bytes scanned CSV vs Parquet, partition pruning, DPU/runtime tuning); cost-aware throughout (serverless-first, teardown, tags). |
| Proficient | 9–10 | One optimization shown; general cost awareness. |
| Developing | 5–8 | Optimization asserted but not measured. |
| Beginning | 0–4 | No optimization or cost consideration. |

### 4. Security & governance — 12 pts

| Band | Points | Description |
|---|---|---|
| Exemplary | 11–12 | Encryption at rest (KMS/SSE), secrets in Secrets Manager, least-privilege reasoning, lifecycle/retention, no secrets in code; PII handling addressed before the AI step. |
| Proficient | 9–10 | Core controls present; minor gaps. |
| Developing | 5–8 | Some controls; notable gaps (e.g., a secret in code). |
| Beginning | 0–4 | Little/no security posture. |

### 5. Communication (report & documentation) — 18 pts
Architecture-Decision Report + Cost/Performance Analysis + repo README + AI-use documentation.

| Band | Points | Description |
|---|---|---|
| Exemplary | 16–18 | Clear, well-structured, diagram(s), honest trade-off discussion; a peer could rebuild from the repo. |
| Proficient | 13–15 | Complete and understandable; some rough edges. |
| Developing | 7–12 | Incomplete or unclear in places. |
| Beginning | 0–6 | Missing or inadequate. |

## Presentation & Defense rubric (→ 5% of course grade)

| Criterion | Weight | What earns full marks |
|---|---|---|
| Live demo | 30% | Pipeline demonstrated working end to end (or a clean recorded run). |
| Architecture defense | 35% | Answers *why* for the key choices; handles "what if the data were 1000× bigger?" |
| Cost/performance reasoning | 20% | Explains the measured optimization and further ideas. |
| Clarity & time management | 15% | Within time; clear visuals; confident, honest. |

## Authorship note
The live defense confirms authorship. A student who cannot explain and defend their own pipeline/report cannot earn the Proficient+ bands regardless of what the artifact shows (syllabus §14).
