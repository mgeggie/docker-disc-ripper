#!/bin/bash

WATCH_DIR="${WATCH_DIR:-/watch}"
OUTPUT_DIR="${OUTPUT_DIR:-/output}"
STABLE_TIME="${STABLE_TIME:-60}"
CHECK_INTERVAL="${CHECK_INTERVAL:-30}"
KEEP_SOURCE="${KEEP_SOURCE:-0}"
VAAPI_DEVICE="${VAAPI_DEVICE:-/dev/dri/renderD128}"
VIDEO_BITRATE="${VIDEO_BITRATE:-8M}"

mkdir -p "$OUTPUT_DIR"

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"; }

# Returns true if the file hasn't been modified in $STABLE_TIME seconds
is_stable() {
    local file="$1"
    local mod_time current_time
    mod_time=$(stat -c%Y "$file" 2>/dev/null) || return 1
    current_time=$(date +%s)
    [ $(( current_time - mod_time )) -ge "$STABLE_TIME" ]
}

encode_file() {
    local input="$1"
    # Preserve subdirectory structure relative to watch dir
    local rel="${input#$WATCH_DIR/}"
    local output="${OUTPUT_DIR}/${rel%.mkv}.mkv"
    local logfile
    logfile=$(mktemp /tmp/ffmpeg_XXXXXX.log)

    mkdir -p "$(dirname "$output")"
    log "Encoding: $rel"

    # Stream ffmpeg log to docker via background tail + tr, so ffmpeg never
    # blocks on a full pipe regardless of how fast docker drains its logs.
    tail -f "$logfile" | tr '\r' '\n' &
    local tail_pid=$!

    ffmpeg -y \
        -stats_period 5 \
        -hwaccel vaapi \
        -hwaccel_device "$VAAPI_DEVICE" \
        -hwaccel_output_format vaapi \
        -i "$input" \
        -vf 'scale_vaapi=format=nv12' \
        -c:v hevc_vaapi \
        -rc_mode VBR \
        -b:v "$VIDEO_BITRATE" \
        -c:a copy \
        -sn \
        -max_muxing_queue_size 9999 \
        "$output" \
        </dev/null 2>>"$logfile"
    local exit_code=$?

    # Let tail flush remaining log output before killing it
    sleep 1
    kill "$tail_pid" 2>/dev/null
    wait "$tail_pid" 2>/dev/null
    rm -f "$logfile"

    if [ "$exit_code" -eq 0 ]; then
        log "Done: $rel"
        if [ "$KEEP_SOURCE" = "0" ]; then
            rm -f "$input"
            local dir; dir="$(dirname "$input")"
            [ "$dir" != "$WATCH_DIR" ] && rmdir "$dir" 2>/dev/null || true
        fi
    else
        log "ERROR: Failed to encode $rel (exit code $exit_code)"
        rm -f "$output"
    fi
}

log "Watching $WATCH_DIR (check every ${CHECK_INTERVAL}s, stable after ${STABLE_TIME}s)"

# Track files currently being processed to avoid re-queuing mid-encode
declare -A in_progress

while true; do
    while IFS= read -r -d '' file; do
        [ "${in_progress[$file]+_}" ] && continue
        if is_stable "$file"; then
            in_progress[$file]=1
            encode_file "$file"
            unset "in_progress[$file]"
        fi
    done < <(find "$WATCH_DIR" -name "*.mkv" -print0 2>/dev/null)
    sleep "$CHECK_INTERVAL"
done
