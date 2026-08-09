"""Lab 11 — Retrieval-Augmented Generation over the event vector store.

Retrieval uses the open-source FAISS index from Lab 10, so the part that decides
answer *quality* runs with no API key and no cloud dependency. Generation calls
an external LLM with the student's own key.

The split is deliberate: retrieval is where RAG succeeds or fails, and you can
iterate on it for free. A wrong retrieved record produces a confident wrong
answer no matter which model generates it.

Setup:
    pip install sentence-transformers faiss-cpu anthropic
    source labs/_harness/env.sh                  # exports LAB_COL_*
    export ANTHROPIC_API_KEY=sk-ant-...          # your own key
    # (Lab 10 must have produced events.faiss + events_meta.json)
Run:
    python rag.py "Which records mention a payment problem?"
"""
import json
import os
import sys

import faiss
from sentence_transformers import SentenceTransformer

# Your dataset names its columns differently from your neighbour's; the harness
# exports which column plays which role.
ZONE_COL = os.environ.get("LAB_COL_ZONE", "pickup_zone")
AMOUNT_COL = os.environ.get("LAB_COL_AMOUNT", "fare_amount")
TEXT_COL = os.environ.get("LAB_COL_TEXT", "driver_notes")

_MODEL = SentenceTransformer("all-MiniLM-L6-v2")
_INDEX = faiss.read_index("events.faiss")
_META = json.load(open("events_meta.json"))


# Below this similarity the retrieved records are not really about the question,
# and answering from them invents rather than grounds. Tune it on your own data.
MIN_SIMILARITY = float(os.environ.get("LAB_RAG_MIN_SIMILARITY", 0.25))


def retrieve(question, k=3, min_similarity=None):
    """Return the k most semantically similar records (no LLM needed)."""
    threshold = MIN_SIMILARITY if min_similarity is None else min_similarity
    v = _MODEL.encode([question], normalize_embeddings=True).astype("float32")
    scores, ids = _INDEX.search(v, k)
    return [_META[i] for i, s in zip(ids[0], scores[0]) if s >= threshold]


def build_prompt(question, context_rows):
    context = "\n".join(
        f"- zone={r.get(ZONE_COL)}, amount=${r.get(AMOUNT_COL)}, notes={r.get(TEXT_COL)}"
        for r in context_rows
    )
    if not context:
        # Nothing cleared the similarity threshold. Say so rather than inviting
        # the model to fill the gap.
        context = "(no records matched this question)"
    return (
        "Answer the question using ONLY the context below. "
        "If the context does not contain the answer, say that you do not know. "
        "Cite the records you used.\n\n"
        f"Context:\n{context}\n\nQuestion: {question}"
    )


def answer(question):
    prompt = build_prompt(question, retrieve(question))
    # --- BYO-key generation (Anthropic example; swap for any provider) ---
    import anthropic

    client = anthropic.Anthropic(api_key=os.environ["ANTHROPIC_API_KEY"])
    resp = client.messages.create(
        model="claude-haiku-4-5-20251001",  # cheap; fine for a lab
        max_tokens=300,
        messages=[{"role": "user", "content": prompt}],
    )
    return resp.content[0].text


if __name__ == "__main__":
    q = sys.argv[1] if len(sys.argv) > 1 else "Which records mention a payment problem?"
    print("Q:", q)
    print("Retrieved:", [r.get(ZONE_COL) for r in retrieve(q)])
    print("A:", answer(q))
