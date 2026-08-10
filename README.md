# DSBA 6190 — Cloud Computing for Data Analytics · Lab Suite

Student-facing labs for **DSBA 6190** at UNC Charlotte (School of Data Science).
Free for any instructor to use and adapt — see [Licence](#licence).

Fourteen weekly labs and a capstone, building one cumulative cloud data pipeline —
ingestion (batch and streaming), distributed transformation, lakehouse storage,
dimensional modelling, a vector/RAG layer, serving, monitoring and security.

Everything runs **locally on your own machine**. There is no AWS account, no
credentials to manage, and no cost.

## Start here

**[📘 Lab Manual (PDF)](docs/DSBA-6190-Lab-Manual-Fall-2026.pdf)** — the full handouts,
setup, dataset choice, troubleshooting and command reference in one document.

**[📄 Course Syllabus (PDF)](docs/DSBA-6190-Syllabus-Fall-2026.pdf)**

## Quick start

```bash
# 1. Start the local AWS emulator (needs Docker)
./labs/_harness/ministack.sh up
./labs/_harness/ministack.sh status      # expect: "labs need: all present"

# 2. Python environment
python3 -m venv .venv && source .venv/bin/activate
pip install -r labs/requirements.txt

# 3. Identify yourself and choose your dataset (Week 1, once)
export LAB_STUDENT_ID=<your-ninernet-id>
export LAB_DATASET=<mobility|energy|logistics|health>

# 4. Run the first lab's self-check — it should be RED before you build
cd labs/lab01-setup-s3 && ./test.sh
```

## How the labs work

Every lab is **test-driven**. Run `./test.sh` *before* you start: it fails, and each
failing line names something that does not yet exist. Build until they turn green.
That same test is the grader's oracle, so "done" is never ambiguous.

The labs are **cumulative** — Lab 2 queries what Lab 1 landed, Lab 8 models what Lab 2
converted. Run them in order and keep your data-lake bucket; it *is* your capstone,
accumulating one milestone at a time.

## Choose your dataset

Four Charlotte businesses, four **different schemas** — different column names, column
counts and units. You pick one in Week 1 and carry it all semester, which means no
classmate's SQL runs unchanged against your data.

| `LAB_DATASET` | Client | One row is | Measure |
|---|---|---|---|
| `mobility` | Queen City Mobility | a rideshare trip | miles |
| `energy` | Carolina Charge Network | a charging session | kWh |
| `logistics` | Piedmont Parcel | a parcel delivery | kilograms |
| `health` | Mecklenburg Community Clinics | a clinic visit | minutes |

```bash
python3 labs/_data/generate.py --list
```

Your extract is about **a million rows**, generated on first run rather than committed.
It arrives carrying the defects an operational system really produces — duplicate ids,
null zones, unparseable timestamps, negative amounts, and a category that only appears
mid-quarter. Those are deliberate. Noticing them is the first job.

## What's in here

| Path | What it is |
|---|---|
| `labs/labNN-*/README.md` | The handout for each lab |
| `labs/labNN-*/test.sh` | The acceptance test you run |
| `labs/_harness/` | Shared helpers every lab sources |
| `labs/_data/` | The dataset generator |
| `capstone/` | Capstone brief, rubric, templates, acceptance check |
| `docs/` | Lab manual and syllabus, as PDFs |

Reference solutions are **not** published here.

## Requirements

Docker, Python 3.10+, and about **7 GB** of disk — most of it two one-time downloads
you should start before you need them:

```bash
docker pull amazon/aws-glue-libs:glue_libs_4.0.0_image_01   # ~5.5 GB, Lab 5 onward
pip install -r labs/requirements.txt                        # ~1 GB (PyTorch), Labs 10-11
```

## For instructors

Take it. Fork it, swap the datasets for ones your students care about, cut the
labs that do not fit your term, rewrite the scenarios for your own city.

The pieces most worth stealing even if you teach something else entirely:

- **`labs/_harness/`** — the test harness. Each lab ships an executable
  acceptance test that students self-check against and you grade with, so
  "done" is never a judgement call.
- **`labs/_data/generate.py`** — a deterministic generator that produces
  realistic data-quality defects in *known quantities*, and a manifest the
  tests assert against instead of hardcoded numbers. That is what lets one
  test suite be correct for four different schemas.

The 62-page [lab manual](docs/DSBA-6190-Lab-Manual-Fall-2026.pdf) documents the
setup, the per-lab timings, and — deliberately — which emulated behaviours are
real and which are configuration the local environment records but does not act
on, so nobody mistakes a green check for something it is not.

Questions, corrections, or war stories from your own run of it are welcome.

## Licence

Dual-licensed, because this repository holds two different kinds of work:

| What | Licence |
|---|---|
| Harness, generator, tests, starter code (`labs/_harness/`, `labs/_data/`, `test.sh`, `check.py`, `src/`, `scripts/`) | [MIT](LICENSE-MIT) |
| Handouts, manual, syllabus, capstone brief, rubric, templates | [CC BY 4.0](LICENSE-CC-BY-4.0) |

See [LICENSE](LICENSE) for the full breakdown. Attribution for the content:

> "DSBA 6190 Cloud Data Engineering Lab Series" by Frazier A. Smith
> ([vfrazier.app](https://vfrazier.app)), licensed under CC BY 4.0.

## Getting help

Paste the **failing assertion line**, not a description of it. `expected [998900] but
got [999150]` is a diagnosable problem; "my fact table is wrong" is not. The manual's
troubleshooting section covers the five failures that account for most lost time.

---

Built by [Frazier A. Smith](https://vfrazier.app) · UNC Charlotte, School of Data Science
More teaching resources: **[vfrazier.app](https://vfrazier.app)**
