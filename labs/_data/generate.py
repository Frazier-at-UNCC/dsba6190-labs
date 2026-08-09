#!/usr/bin/env python3
"""Generate the DSBA 6910 source extract.

The extract stands in for a nightly dump from an operational system. It is
deliberately *not* clean — an operational system produces duplicates, nulls,
malformed timestamps and new categories that appear mid-quarter, and a data
engineer's job starts with noticing them.

Everything here is deterministic: the same dataset, seed and row count produce a
byte-identical file, so acceptance tests can assert exact numbers. The ground
truth is written alongside the CSV as manifest.json rather than hardcoded into
the tests, which is what lets every lab work against whichever dataset you chose
in Week 1.

    python3 generate.py --dataset mobility --rows 1000000 --out trips.csv
    python3 generate.py --list
"""

from __future__ import annotations

import argparse
import csv
import json
import os
import random
import sys
from datetime import datetime, timedelta

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from datasets import DATASETS, PLACES, ROADS, ROLES  # noqa: E402


def weighted(entries: list[tuple[str, int]], rng: random.Random) -> str:
    return rng.choices([n for n, _ in entries], weights=[w for _, w in entries], k=1)[0]


def make_note(spec: dict, rng: random.Random) -> str:
    return (rng.choice(spec["notes"])
            .replace("{place}", rng.choice(PLACES))
            .replace("{road}", rng.choice(ROADS))
            .replace("{n}", str(rng.randint(2, 15))))


def generate(dataset: str, rows: int, seed: int, out_path: str) -> dict:
    spec = DATASETS[dataset]
    rng = random.Random(seed)
    start = datetime(2026, 1, 1)
    quarter_days = 90
    late_zone_starts = start + timedelta(days=60)   # final month only

    # Defect volumes scale with the extract but stay a small fraction of it,
    # the way real upstream breakage does.
    n_null_zone = max(3, rows // 2000)
    n_bad_ts = max(3, rows // 2500)
    n_neg_amount = max(2, rows // 5000)
    n_dupes = max(2, rows // 4000)

    taken: set[int] = set()

    def pick_rows(n: int) -> set[int]:
        chosen: set[int] = set()
        while len(chosen) < n:
            r = rng.randrange(rows)
            if r not in taken:
                chosen.add(r)
                taken.add(r)
        return chosen

    null_zone_rows = pick_rows(n_null_zone)
    bad_ts_rows = pick_rows(n_bad_ts)
    neg_amount_rows = pick_rows(n_neg_amount)

    zone_counts: dict[str, int] = {}
    category_counts: dict[str, int] = {}
    clean_rows = 0
    late_zone_rows = 0

    q_mu, q_sigma = spec["quantity_lognorm"]
    q_lo, q_hi = spec["quantity_bounds"]
    r_lo, r_hi = spec["rate_range"]
    m_lo, m_hi = spec["minutes_per_unit"]

    os.makedirs(os.path.dirname(os.path.abspath(out_path)) or ".", exist_ok=True)
    with open(out_path, "w", newline="") as fh:
        w = csv.writer(fh, quoting=csv.QUOTE_MINIMAL)
        columns = spec["columns"]
        roles = spec["roles"]
        party_col = spec.get("party_column")
        extra = spec.get("extra", {})
        w.writerow(columns)

        dup_payloads: list[list] = []
        dup_targets = {rng.randrange(rows) for _ in range(n_dupes)}

        for i in range(rows):
            offset = timedelta(days=rng.randrange(quarter_days),
                               minutes=rng.randrange(24 * 60),
                               seconds=rng.randrange(60))
            began = start + offset

            if began >= late_zone_starts and rng.random() < 0.04:
                zone = spec["late_zone"]
                late_zone_rows += 1
            else:
                zone = weighted(spec["zones"], rng)

            quantity = round(min(max(rng.lognormvariate(q_mu, q_sigma), q_lo), q_hi), 2)
            minutes = max(3, int(quantity * rng.uniform(m_lo, m_hi)))
            ended = began + timedelta(minutes=minutes)
            amount = round(spec["base_amount"] + quantity * rng.uniform(r_lo, r_hi)
                           + rng.uniform(0, 3), 2)
            category = weighted(spec["categories"], rng)
            party = rng.choices([1, 2, 3, 4, 5, 6], weights=[62, 20, 9, 6, 2, 1])[0]

            began_s = began.strftime("%Y-%m-%d %H:%M:%S")
            ended_s = ended.strftime("%Y-%m-%d %H:%M:%S")
            zone_out, amount_out, is_clean = zone, amount, True

            if i in null_zone_rows:
                zone_out, is_clean = "", False
            if i in bad_ts_rows:
                # What upstream emits when a timezone conversion fails: a
                # non-date string sitting in a date column.
                began_s, is_clean = "not-a-timestamp", False
            if i in neg_amount_rows:
                amount_out, is_clean = -abs(amount), False

            values = {
                roles["id"]: i + 1,
                roles["start"]: began_s,
                roles["end"]: ended_s,
                roles["quantity"]: quantity,
                roles["amount"]: amount_out,
                roles["category"]: category,
                roles["zone"]: zone_out,
                roles["text"]: make_note(spec, rng),
            }
            if party_col:
                values[party_col] = party
            for name, opt in extra.items():
                if isinstance(opt, list):
                    values[name] = rng.choice(opt)
                elif isinstance(opt, str) and opt.startswith("id:"):
                    values[name] = opt[3:].format(rng.randrange(1, 500))
            row = [values[c] for c in columns]
            w.writerow(row)

            if is_clean:
                clean_rows += 1
                zone_counts[zone_out] = zone_counts.get(zone_out, 0) + 1
                category_counts[category] = category_counts.get(category, 0) + 1

            if i in dup_targets:
                dup_payloads.append(row)

        # Re-emit rows verbatim, record_id included. This is what a retried
        # upstream export looks like, and it is why record_id cannot be trusted
        # as a primary key without a dedupe step.
        for row in dup_payloads:
            w.writerow(row)

    return {
        "dataset": dataset,
        "client": spec["client"],
        "event": spec["event"],
        "quantity_unit": spec["quantity_unit"],
        "generator": {"rows_requested": rows, "seed": seed},
        "columns": spec["columns"],
        "roles": spec["roles"],
        "total_rows": rows + len(dup_payloads),
        "clean_rows": clean_rows,
        "distinct_record_ids": rows,
        "duplicate_rows": len(dup_payloads),
        "defects": {
            "null_zone": len(null_zone_rows),
            "malformed_started_at": len(bad_ts_rows),
            "negative_amount": len(neg_amount_rows),
            "duplicate_record_id": len(dup_payloads),
        },
        "distinct_zones_clean": len(zone_counts),
        "zones": sorted(zone_counts),
        "late_arriving_zone": spec["late_zone"],
        "late_arriving_zone_rows": late_zone_rows,
        "distinct_categories": len(category_counts),
        "categories": sorted(category_counts),
        "zone_counts": dict(sorted(zone_counts.items(), key=lambda kv: -kv[1])),
        "date_range": {"start": "2026-01-01", "days": quarter_days},
    }


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dataset", default=os.environ.get("LAB_DATASET", "mobility"),
                    choices=sorted(DATASETS))
    ap.add_argument("--rows", type=int,
                    default=int(os.environ.get("LAB_DATA_ROWS", 1_000_000)))
    ap.add_argument("--seed", type=int, default=6190)
    ap.add_argument("--out", default="events.csv")
    ap.add_argument("--manifest", default=None)
    ap.add_argument("--list", action="store_true", help="show the dataset options")
    args = ap.parse_args()

    if args.list:
        print("Dataset options (choose one in Week 1 and keep it all semester):\n")
        for key, spec in sorted(DATASETS.items()):
            print(f"  {key:<10} {spec['client']}")
            print(f"  {'':<10} {spec['blurb']}")
            print(f"  {'':<10} one row per {spec['event']}; "
                  f"quantity is {spec['quantity_unit']}\n")
        return

    manifest = generate(args.dataset, args.rows, args.seed, args.out)
    manifest_path = args.manifest or os.path.join(
        os.path.dirname(os.path.abspath(args.out)), "manifest.json")
    with open(manifest_path, "w") as fh:
        json.dump(manifest, fh, indent=2)

    size_mb = os.path.getsize(args.out) / 1e6
    print(f"wrote {args.out}  ({manifest['total_rows']:,} rows, {size_mb:.1f} MB)")
    print(f"  dataset         {manifest['dataset']} — {manifest['client']}")
    print(f"  clean rows      {manifest['clean_rows']:,}")
    print(f"  distinct zones  {manifest['distinct_zones_clean']} "
          f"(incl. late-arriving '{manifest['late_arriving_zone']}')")
    print(f"  defects         {manifest['defects']}")


if __name__ == "__main__":
    main()
