"""Lab 11 self-check.

Verifies the RETRIEVAL half deterministically (no API key needed), and checks
whether generation is wired up. Run from the directory holding trips.faiss:
    python check.py
"""
import importlib.util
import os
import sys

FAILS = 0


def ok(cond, msg):
    global FAILS
    print(("  PASS  " if cond else "  FAIL  ") + msg)
    if not cond:
        FAILS += 1


ok(os.path.exists("events.faiss"), "Lab 10 index 'events.faiss' present")
ok(os.path.exists("src/rag.py") or os.path.exists("rag.py"), "rag.py present")

rag_path = "src/rag.py" if os.path.exists("src/rag.py") else "rag.py"
spec = importlib.util.spec_from_file_location("rag", rag_path)
rag = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rag)

# Retrieval must work with no LLM key.
hits = rag.retrieve("a problem with payment", k=3)
ok(len(hits) > 0, f"retrieve() returns grounded rows (got {len(hits)})")
ok(all(rag.ZONE_COL in h for h in hits), "retrieved rows carry metadata")

prompt = rag.build_prompt("test?", hits)
ok("Context:" in prompt and "Question:" in prompt, "prompt grounds the LLM in retrieved context")

# A question nothing in the corpus supports must retrieve nothing and produce a
# prompt that tells the model to decline rather than invent.
nonsense = rag.retrieve("quarterly dividend policy for shareholders", k=3)
ok(len(nonsense) == 0, f"off-topic question retrieves nothing (got {len(nonsense)})")
ok("no records matched" in rag.build_prompt("q?", nonsense),
   "unanswerable question yields a refusal-shaped prompt")

# Generation is optional in the self-check (needs the student's key).
if os.environ.get("ANTHROPIC_API_KEY"):
    try:
        out = rag.answer("Which records mention a payment problem?")
        ok(isinstance(out, str) and len(out) > 0, "LLM answer generated (BYO key)")
    except Exception as e:  # noqa: BLE001
        ok(False, f"LLM call failed: {e}")
else:
    print("  SKIP  LLM generation (set ANTHROPIC_API_KEY to test end-to-end)")

print()
print("  RESULT:", "GREEN" if FAILS == 0 else f"{FAILS} FAILED")
sys.exit(1 if FAILS else 0)
