#!/bin/bash

# Runs each time a download completes:
#   1. Pauses the finished download so it doesn't seed
#   2. Watches the remaining downloads, and pauses any that get stuck
#   3. Quits Transmission once nothing is left to download

# Pause stuck downloads after this many minutes with nothing downloading.
# Set to 0 to wait for them forever.
STUCK_MINUTES=30

# Apps on macOS don't get the Terminal's PATH, so add the Homebrew/MacPorts folders
export PATH="/opt/homebrew/bin:/usr/local/bin:/opt/local/bin:$PATH"

LOG="$HOME/Library/Logs/quit-transmission-when-done.log"
PID_FILE="$HOME/Library/Caches/quit-transmission-when-done.pid"
mkdir -p "$(dirname "$LOG")" "$(dirname "$PID_FILE")"

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"
}

# Prints "<verifying> <unfinished> <not stopped> <downloading> <finished ids> <idle ids>".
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
        else if (status ~ /^(Downloading|Up & Down)/) { unfinished++; downloading++ }
        else if (!stopped) {
            id = $1
            sub(/\*/, "", id)    # "*" marks a torrent with a tracker error
            if (complete) finished = finished (finished ? "," : "") id
            else {
                unfinished++
                if (status ~ /^Idle/) idle = idle (idle ? "," : "") id
            }
        }
    }
    END {
        if (!col) exit 1
        print verifying+0, unfinished+0, running+0, downloading+0, (finished ? finished : "none"), (idle ? idle : "none")
    }'
}

# Only the newest copy of this script keeps running. Older ones see that the
# id in this file is no longer theirs, and exit.
echo $$ > "$PID_FILE"

# Give Transmission a moment to update the finished torrent and start the next
sleep 5

WATCHING=0         # 1 once the first check is done
LAST_UNFINISHED=""
QUIET_CHECKS=0     # checks in a row with nothing downloading

while true; do
    [ "$(cat "$PID_FILE" 2>/dev/null)" = "$$" ] || exit 0

    if ! COUNTS=$(get_counts); then
        log "ERROR: could not read the torrent list. Not quitting."
        exit 1
    fi
    read -r VERIFYING UNFINISHED RUNNING DOWNLOADING FINISHED_IDS IDLE_IDS <<< "$COUNTS"

    # Wait for verifying to end, because pausing would cancel it
    if [ "$VERIFYING" -gt 0 ]; then
        sleep 5
        continue
    fi

    # A download finished while watching. Give verifying time to start, and the
    # new copy of this script time to take over.
    if [ "$WATCHING" -eq 1 ] && [ "$FINISHED_IDS" != "none" ]; then
        WATCHING=0
        sleep 10
        continue
    fi

    # Pause finished downloads so they don't seed
    if [ "$FINISHED_IDS" != "none" ]; then
        if transmission-remote -t "$FINISHED_IDS" --stop >> "$LOG" 2>&1; then
            log "Paused finished download(s), id: $FINISHED_IDS"
        else
            log "ERROR: could not pause finished download(s), id: $FINISHED_IDS"
        fi
    fi

    [ "$UNFINISHED" -eq 0 ] && break

    if [ "$UNFINISHED" != "$LAST_UNFINISHED" ]; then
        log "$UNFINISHED download(s) still to finish. Not quitting."
        LAST_UNFINISHED=$UNFINISHED
    fi

    # Pause stuck downloads, which also lets the next one in the queue start
    if [ "$DOWNLOADING" -gt 0 ]; then
        QUIET_CHECKS=0
    else
        QUIET_CHECKS=$((QUIET_CHECKS + 1))
    fi
    # There are two checks a minute
    if [ "$STUCK_MINUTES" -gt 0 ] && [ "$QUIET_CHECKS" -gt $((STUCK_MINUTES * 2)) ]; then
        if [ "$IDLE_IDS" != "none" ]; then
            if transmission-remote -t "$IDLE_IDS" --stop >> "$LOG" 2>&1; then
                log "Paused stuck download(s) after $STUCK_MINUTES minutes, id: $IDLE_IDS"
            else
                log "ERROR: could not pause stuck download(s), id: $IDLE_IDS"
            fi
        fi
        QUIET_CHECKS=0
    fi

    WATCHING=1
    sleep 30
done

# Nothing left to download: make sure every torrent is paused
if ! transmission-remote -t all --stop >> "$LOG" 2>&1; then
    log "ERROR: could not pause the torrents. Not quitting."
    exit 1
fi

# Quit only after every torrent is confirmed paused (wait up to 30 seconds)
for _ in {1..15}; do
    sleep 2
    if COUNTS=$(get_counts); then
        read -r VERIFYING UNFINISHED RUNNING DOWNLOADING FINISHED_IDS IDLE_IDS <<< "$COUNTS"
        if [ "$RUNNING" -eq 0 ]; then
            log "All downloads finished and paused. Quitting Transmission."
            osascript -e 'tell application "Transmission" to quit' >> "$LOG" 2>&1
            exit
        fi
    fi
done

log "ERROR: torrents did not pause in time. Not quitting."
exit 1
