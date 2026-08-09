# Capstone Presentation & Defense Guide (Week 16)

**Format:** individual · **~10 minutes** presentation + **~5 minutes** Q&A/defense · graded per the presentation rubric in `RUBRIC.md`.

## Suggested slide flow (7–9 slides)

1. **Title** — your name, dataset, one-line pipeline summary.
2. **The problem / use case** — who consumes this data and why.
3. **Architecture diagram** — the whole pipeline on one slide (reuse the ADR diagram).
4. **Live demo** — run `capstone/check.sh` (green), then show one real query/result and the AI/RAG answer. *(Record a backup video in case of live-demo trouble.)*
5. **Two key decisions** — pick the two most interesting service choices and defend the trade-offs.
6. **The measured optimization** — before/after numbers from your cost/performance analysis.
7. **Security & governance** — encryption, secrets, and how you'd handle PII.
8. **Constraints & what's next** — environment substitutions, the data-quality
   policy you chose and why, and two improvements you would make next.

## What the defense will probe

Be ready for:
- *"Why <service> and not <alternative>?"* — for each major box.
- *"What breaks first at 1000× the data, and what do you do?"*
- *"Walk me through what happens when the transform step fails at 2 a.m."* (orchestration, retries, alerting).
- *"Where does a secret live, and who can read the curated zone?"* (security/least privilege).
- *"Show me the number behind your optimization claim."*

## Tips

- **Demo the check, don't narrate it** — a green `check.sh` + one real result beats slides of bullet points.
- **Own the constraints** — "Bedrock is blocked, so I used FAISS + a BYO-key LLM" is a *strong* answer, not an apology.
- **Have your numbers ready** — the optimization figure is the single most-asked question.
- **Be honest about limits** — "this wouldn't scale because…" earns more than overclaiming.

## Logistics
- Slides + a backup demo recording submitted by the Week-16 deadline.
- After grading, **tear down** your billable resources (see each lab's cleanup + the cost analysis teardown table).
