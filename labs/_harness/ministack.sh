#!/usr/bin/env bash
# DSBA 6910 — MiniStack lifecycle helper.
#
#   ./ministack.sh up       start the emulator (pulls the image on first run)
#   ./ministack.sh down     stop it, KEEPING your work
#   ./ministack.sh reset    wipe all emulated state, keep the container
#   ./ministack.sh destroy  remove the container AND delete your work
#   ./ministack.sh status   show health + which services are up
#   ./ministack.sh logs     tail the container log
#
# The `full` image is required: it carries DuckDB, which backs Athena.
#
# Your work lives in a named Docker volume, not inside the container, so it
# survives `down`, a Docker restart, and a reboot. Only `reset` and `destroy`
# throw it away. This matters because the labs are cumulative: the bucket and
# catalogue you build in Week 1 are still being read in Week 14, and they are
# what the capstone is graded on.

set -uo pipefail

NAME="${MINISTACK_NAME:-ministack}"
IMAGE="${MINISTACK_IMAGE:-ministackorg/ministack:full}"
PORT="${MINISTACK_PORT:-4566}"
VOLUME="${MINISTACK_VOLUME:-dsba6190-ministack-data}"
URL="http://localhost:${PORT}"

up() {
  if docker ps --format '{{.Names}}' | grep -qx "$NAME"; then
    echo "MiniStack already running on ${URL}"
    return 0
  fi
  # A stopped container still holds your work, so restart it rather than
  # replacing it.
  if docker ps -a --format '{{.Names}}' | grep -qx "$NAME"; then
    echo "Restarting MiniStack (your work is preserved)…"
    docker start "$NAME" >/dev/null || return 1
  else
    docker volume create "$VOLUME" >/dev/null 2>&1
    echo "Starting MiniStack (${IMAGE}) on port ${PORT}…"
    # Two separate persistence switches, and the labs need both:
    #
    #   S3_PERSIST=1    writes bucket contents to disk. Required, not a
    #                   preference — Athena's DuckDB engine reads objects off
    #                   the filesystem, so without it every query over a Glue
    #                   table fails with "No files found".
    #   PERSIST_STATE=1 saves the *other* services — the Glue catalogue, KMS
    #                   keys, secrets, streams, state machines, alarms — on
    #                   shutdown and reloads them on start. It defaults to OFF,
    #                   which means a restart silently empties your catalogue
    #                   while leaving the files in place.
    #
    # Both write under /tmp/ministack-data, which is a named volume, so the work
    # outlives the container itself. The Docker socket lets Lambda and Glue
    # Spark jobs run in real containers.
    docker run -d --name "$NAME" \
      -p "${PORT}:4566" \
      -v /var/run/docker.sock:/var/run/docker.sock \
      -v "${VOLUME}:/tmp/ministack-data" \
      -e LOG_LEVEL=INFO \
      -e S3_PERSIST=1 \
      -e PERSIST_STATE=1 \
      -e STATE_DIR=/tmp/ministack-data/state \
      "$IMAGE" >/dev/null || return 1
  fi

  printf 'Waiting for health'
  for _ in $(seq 1 30); do
    if curl -fsS --max-time 2 "${URL}/_ministack/health" >/dev/null 2>&1; then
      echo " — ready at ${URL}"
      return 0
    fi
    printf '.'; sleep 1
  done
  echo " — TIMEOUT. Check: docker logs ${NAME}" >&2
  return 1
}

# Stop gracefully. SIGTERM is what triggers the state save, so `docker kill`
# (or a hard machine crash) loses whatever changed since the last start.
down() {
  if docker stop -t 30 "$NAME" >/dev/null 2>&1; then
    echo "MiniStack stopped. Your work is preserved — './ministack.sh up' brings it back."
  else
    echo "MiniStack was not running."
  fi
}

destroy() {
  printf 'This deletes your data lake, catalogue, keys and secrets. Type DESTROY to confirm: '
  read -r reply
  if [ "$reply" != "DESTROY" ]; then echo "Cancelled."; return 1; fi
  docker rm -f "$NAME" >/dev/null 2>&1
  docker volume rm "$VOLUME" >/dev/null 2>&1
  echo "Container and data volume removed."
}

reset() {
  curl -fsS -X POST "${URL}/_ministack/reset" >/dev/null \
    && echo "MiniStack state wiped." \
    || { echo "Reset failed — is MiniStack running?" >&2; return 1; }
}

status() {
  if ! curl -fsS --max-time 3 "${URL}/_ministack/health" -o /tmp/_ms_health.json 2>/dev/null; then
    echo "MiniStack is NOT reachable at ${URL}"; return 1
  fi
  python3 - <<'PY'
import json
d = json.load(open('/tmp/_ms_health.json'))
svc = d.get('services', d)
print(f"MiniStack {d.get('version','?')} ({d.get('edition','?')} edition) — {len(svc)} services")
need = ['s3','glue','athena','lambda','kinesis','firehose','states',
        'cloudformation','logs','monitoring','kms','secretsmanager','sts']
missing = [n for n in need if svc.get(n) != 'available']
print("  labs need:", "all present" if not missing else f"MISSING {missing}")
if d.get('edition') != 'full':
    print("  WARNING: not the ':full' image — Athena (DuckDB) will not work.")
PY
}

case "${1:-}" in
  up) up ;;
  down) down ;;
  reset) reset ;;
  destroy) destroy ;;
  status) status ;;
  logs) docker logs -f "$NAME" ;;
  *) sed -n '2,9p' "$0"; exit 1 ;;
esac
