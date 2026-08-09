"""Lab 10 — build a vector store over the extract's free-text column.

Uses sentence-transformers (open embeddings) + FAISS (open vector index), so it
runs anywhere — a notebook, Colab, or your laptop — with no managed vector
service involved.

Your dataset's free-text column is named in LAB_COL_TEXT (the harness exports
it), so this script works whichever of the four sources you chose in Week 1.

Setup:
    pip install sentence-transformers faiss-cpu
    source labs/_harness/env.sh
    aws s3 cp "s3://${LAB_BUCKET}/${LAB_RAW_KEY}" events.csv
Run:
    python build_vectors.py [--sample 2000]
"""
import argparse
import csv
import json
import os
import sys

import faiss
from sentence_transformers import SentenceTransformer

ap = argparse.ArgumentParser()
ap.add_argument("--csv", default="events.csv")
# Embedding is the expensive step: roughly a thousand rows per second on a
# laptop CPU, so a million-row extract would take hours and teach nothing extra.
# Sampling is what you would do in practice while iterating on the retrieval
# design, and it is a decision worth making consciously rather than by default.
ap.add_argument("--sample", type=int, default=int(os.environ.get("LAB_VECTOR_SAMPLE", 2000)))
args = ap.parse_args()

TEXT_COL = os.environ.get("LAB_COL_TEXT", "driver_notes")
ZONE_COL = os.environ.get("LAB_COL_ZONE", "pickup_zone")

# 1. Load the free-text column we want to search semantically.
notes, meta = [], []
with open(args.csv, newline="") as f:
    reader = csv.DictReader(f)
    if TEXT_COL not in (reader.fieldnames or []):
        sys.exit(f"column '{TEXT_COL}' not in {args.csv}; "
                 f"found {reader.fieldnames}. Did you source _harness/env.sh?")
    for row in reader:
        if len(notes) >= args.sample:
            break
        text = (row.get(TEXT_COL) or "").strip()
        if not text:
            continue          # a row with no commentary has nothing to embed
        notes.append(text)
        meta.append(row)

print(f"loaded {len(notes)} rows from {args.csv} (column '{TEXT_COL}')")

# 2. Embed the text (384-dim vectors, cosine via normalized inner product).
model = SentenceTransformer("all-MiniLM-L6-v2")
emb = model.encode(notes, normalize_embeddings=True, batch_size=64,
                   show_progress_bar=False).astype("float32")

# 3. Build a FAISS index. IndexFlatIP is *exact* search: it compares the query
#    against every vector. That is the right default at this scale and the wrong
#    one at ten million — see the reflection question.
index = faiss.IndexFlatIP(emb.shape[1])
index.add(emb)

# 4. Persist the index + row metadata for the RAG lab (Lab 11).
faiss.write_index(index, "events.faiss")
with open("events_meta.json", "w") as f:
    json.dump(meta, f)

# 5. Demo: nearest records to a natural-language query.
query = os.environ.get("LAB_VECTOR_QUERY", "a problem with payment")
q = model.encode([query], normalize_embeddings=True).astype("float32")
scores, ids = index.search(q, 3)
print(f"\nQuery: {query!r}")
for rank, (i, s) in enumerate(zip(ids[0], scores[0]), 1):
    print(f"  {rank}. ({s:.3f}) [{meta[i].get(ZONE_COL, '?')}] {notes[i]}")
print(f"\nIndexed {index.ntotal} vectors -> events.faiss")
