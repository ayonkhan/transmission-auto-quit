#!/bin/bash

# Runs each time a download completes:
#   1. Pauses the finished download so it doesn't seed
#   2. Leaves Transmission open while other downloads remain
#   3. Quits Transmission once everything has finished

# Apps on macOS don't get the Terminal's PATH, so add the Homebrew/MacPorts folders
export PATH="/opt/homebrew/bin:/usr/local/bin:/opt/local/bin:$PATH"

LOG="$HOME/Library/Logs/quit-transmission-when-done.log"
mkdir -p "$(dirname "$LOG")"

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"
}

# Prints "<verifying> <unfinished> <not stopped> <finished ids>".
# The ids are comma separated, or "none".
# Fails if Transmission can't be reached.
get_counts() {
    local list
    list=$(transmission-remote -l 2>> "$LOG") || return 1

    printf '%s\n' "$list" | awk '
    # Find where the Status column starts, so torrent names are never matched
    !col { col = index($0, "Status"); eta = index($0, "ETA"); next }
    $1 == "Sum:" || NF == 0 { next }
    {
        status = substr($0, col, 11)
        stopped = (status ~ /^(Stopped|Finished)/)
        complete = ($2 == "100%" && substr($0, eta, 4) == "Done")

        if (!stopped) running++
        if (status ~ /^(Verifying|Will Verify)/) verifying++
        else if (status ~ /^(Downloading|Up & Down)/) unfinished++
        else if (!stopped && !complete) unfinished++
        else if (!stopped) {
            id = $1
            sub(/\*/, "", id)    # "*" marks a torrent with a tracker error
            ids = ids (ids ? "," : "") id
        }
    }
    END {
        if (!col) exit 1
        print verifying+0, unfinished+0, running+0, (ids ? ids : "none")
    }'
}

# Give Transmission a moment to update the finished torrent and start the next
sleep 5

# Wait for verifying to end, because pausing would cancel it
while true; do
    if ! COUNTS=$(get_counts); then
        log "ERROR: could not read the torrent list. Not quitting."
        exit 1
    fi
    read -r VERIFYING UNFINISHED RUNNING FINISHED_IDS <<< "$COUNTS"

    [ "$VERIFYING" -eq 0 ] && break
    sleep 5
done

# Pause finished downloads so they don't seed
if [ "$FINISHED_IDS" != "none" ]; then
    if transmission-remote -t "$FINISHED_IDS" --stop >> "$LOG" 2>&1; then
        log "Paused finished download(s), id: $FINISHED_IDS"
    else
        log "ERROR: could not pause finished download(s), id: $FINISHED_IDS"
    fi
fi

# This script runs again when the next download completes
if [ "$UNFINISHED" -gt 0 ]; then
    log "$UNFINISHED download(s) still to finish. Not quitting."
    exit 0
fi

# Nothing left to download: make sure every torrent is paused
if ! transmission-remote -t all --stop >> "$LOG" 2>&1; then
    log "ERROR: could not pause the torrents. Not quitting."
    exit 1
fi

# Quit only after every torrent is confirmed paused (wait up to 30 seconds)
for _ in {1..15}; do
    sleep 2
    if COUNTS=$(get_counts); then
        read -r VERIFYING UNFINISHED RUNNING FINISHED_IDS <<< "$COUNTS"
        if [ "$RUNNING" -eq 0 ]; then
            log "All downloads finished and paused. Quitting Transmission."
            osascript -e 'tell application "Transmission" to quit' >> "$LOG" 2>&1
            exit
        fi
    fi
done

log "ERROR: torrents did not pause in time. Not quitting."
exit 1
