#!/bin/bash

# Only one run.sh may execute at a time — concurrent runs race on the shared
# tmp/staging directories (and, worse, could race on the server-side merge
# in pushback.sh). Any overlapping invocation exits immediately instead of
# silently corrupting the other one's in-flight state.
LOCKFILE="$HOME/geoscents_stats/.run.lock"
exec 200>"$LOCKFILE"
if ! flock -n 200; then
    echo "$(date): run.sh already running elsewhere — skipping this invocation" >> "$HOME/geoscents_stats/run_log"
    exit 1
fi

LOG_FILE="$HOME/geoscents_stats/run_log"
RUN_LOG_START=$(wc -l < "$LOG_FILE" 2>/dev/null || echo 0)  # where this run's output starts, for the report below
exec > >(tee -a "$LOG_FILE") 2>&1
echo "===== run.sh started $(date) ====="
# Pass MAX_WORKERS through to Python scripts to cap parallelism.
# Usage: MAX_WORKERS=4 bash run.sh
[ -n "$MAX_WORKERS" ] && echo "  MAX_WORKERS=$MAX_WORKERS"

PERF_LOG=/tmp/geoscents_perf.log
> "$PERF_LOG"
_t()   { date +%s; }
_log() { printf "  %-35s %5ds\n" "$1" "$(( $(_t) - $2 ))" | tee -a "$PERF_LOG"; }

cd $HOME/geoscents_stats

# Activate venv so all python3 calls use the project packages
source "$HOME/geoscents_stats/venv/bin/activate"

T_ALL=$(_t)

T=$(_t)
bash scripts/upload_counts.sh
_log "upload_counts.sh" $T

T=$(_t)
rm -rf tmp staging
mkdir tmp staging
./scripts/download.sh
_log "download.sh (scp from server)" $T

T=$(_t)
python3 scripts/merge.py
echo "Done merging"
_log "merge.py" $T

T=$(_t)
bash scripts/pushback.sh
_log "pushback.sh (scp to server)" $T

T=$(_t)
# Crowd heatmap + "closer than X%" data for the game's reveal, built from the freshly merged guesses
# (see geoscents/scripts/build_crowd.js). Small files (~18MB total); the server loads them per map.
node $HOME/geoscents/scripts/build_crowd.js staging staging/crowd > /dev/null && \
    rsync -az staging/crowd/ root@geoscents.net:/scratch/crowd/ && echo "Done uploading crowd files"
_log "crowd files (build + upload)" $T

T=$(_t)
python3 scripts/geolocate.py
echo "Done geolocating"
_log "geolocate.py" $T

T=$(_t)
bash scripts/growth.sh
echo "Done plotting growth"
_log "growth.sh" $T

T=$(_t)
git add -A && git commit -m "auto-update" && git push
_log "git add+commit+push" $T

T=$(_t)
bash scripts/plot_run.sh
echo "Done plotting"
_log "plot_run.sh (total)" $T

_log "TOTAL" $T_ALL

# Report to the server. It checks this once a day and pushes an alert if the report is missing or stale, the run
# logged errors, or the click total didn't grow (see "nightly stats" in geoscents/server/app.js).
total=$(python3 -c "import json; print(json.load(open('metadata.json'))['Total']['num_clicks'])" 2>/dev/null || echo null)
new_clicks=$(tail -1 daily_clicks.csv | cut -d, -f3)
errors=$(tail -n +$((RUN_LOG_START + 1)) "$LOG_FILE" | grep -a -c -E "ERROR|Traceback")
printf '{"finished": "%s", "total_clicks": %s, "new_clicks": %s, "errors": %s}\n' "$(date -u +%FT%TZ)" "$total" "${new_clicks:-null}" "$errors" \
    | ssh root@geoscents.net "cat > /scratch/nightly_status.json" && echo "Reported status to the server"

echo ""
echo "============ TIMING SUMMARY ============"
cat "$PERF_LOG"
echo "========================================"
