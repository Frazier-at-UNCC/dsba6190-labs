"""Lab 10 self-check — verify the vector store was built correctly.

Run in the SAME directory as build_vectors.py output:
    python check.py
Exit 0 = all checks pass.
"""
import json
import os
import sys

FAILS = 0


def ok(cond, msg):
    global FAILS
    print(("  PASS  " if cond else "  FAIL  ") + msg)
    if not cond:
        FAILS += 1


ok(os.path.exists("events.faiss"), "FAISS index file 'events.faiss' exists")
ok(os.path.exists("events_meta.json"), "metadata 'events_meta.json' exists")

if os.path.exists("events.faiss"):
    import faiss

    index = faiss.read_index("events.faiss")
    meta = json.load(open("events_meta.json"))
    ok(index.ntotal > 100, f"index holds a usable number of vectors (got {index.ntotal})")
    ok(len(meta) == index.ntotal,
       f"metadata rows match vectors ({len(meta)} vs {index.ntotal})")

    # A query should return k neighbors with valid ids.
    from sentence_transformers import SentenceTransformer

    model = SentenceTransformer("all-MiniLM-L6-v2")
    q = model.encode(["a problem with payment"], normalize_embeddings=True).astype("float32")
    _, ids = index.search(q, 3)
    ok(len(ids[0]) == 3 and all(0 <= i < index.ntotal for i in ids[0]),
       "similarity query returns 3 valid neighbors")

print()
print("  RESULT:", "GREEN" if FAILS == 0 else f"{FAILS} FAILED")
sys.exit(1 if FAILS else 0)
