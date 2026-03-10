#!/bin/bash
# ourpkill.sh
# Mimics the functionality of pkill: sends a signal to all processes whose
# name matches a given pattern and that belong to the current user.
#
# Usage: ourpkill.sh [-<signal>] <name_pattern>
#
# Arguments:
#   -<signal>      (optional) Signal number to send, e.g. -9 for SIGKILL.
#                  Defaults to -15 (SIGTERM) if not provided.
#   <name_pattern> (required) Name pattern forwarded to ourpgrep.sh.

# ---------------------------------------------------------------------------
# Locate ourpgrep.sh relative to this script's own directory so both scripts
# can be called from any working directory.
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
OURPGREP="$SCRIPT_DIR/ourpgrep.sh"

# Verify that ourpgrep.sh is present and executable
if [ ! -f "$OURPGREP" ]; then
    echo "Error: ourpgrep.sh not found at $OURPGREP" >&2
    exit 1
fi

if [ ! -x "$OURPGREP" ]; then
    echo "Error: ourpgrep.sh is not executable. Run: chmod +x $OURPGREP" >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# Parse arguments
# ---------------------------------------------------------------------------

SIGNAL=15   # Default signal: SIGTERM
PATTERN=""  # Required pattern (set below)

case "$#" in
    1)
        # One argument: it must be the pattern, NOT a signal flag.
        # If the single argument looks like -<number>, the user forgot the pattern.
        if echo "$1" | grep -qE '^-[0-9]+$'; then
            echo "Error: signal flag '$1' provided but name pattern is missing." >&2
            echo "Usage: $0 [-<signal>] <name_pattern>" >&2
            exit 1
        fi
        PATTERN="$1"
        ;;
    2)
        # Two arguments: first must be -<number>, second is the pattern.
        if echo "$1" | grep -qE '^-[0-9]+$'; then
            SIGNAL="${1#-}"
            PATTERN="$2"
        else
            echo "Error: invalid signal argument '$1'. Expected format: -<number> (e.g. -9)" >&2
            echo "Usage: $0 [-<signal>] <name_pattern>" >&2
            exit 1
        fi
        ;;
    *)
        echo "Error: wrong number of arguments." >&2
        echo "Usage: $0 [-<signal>] <name_pattern>" >&2
        exit 1
        ;;
esac

# Reject empty pattern (extra safety guard)
if [ -z "$PATTERN" ]; then
    echo "Error: name pattern must not be empty." >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# Find matching PIDs via ourpgrep.sh
# ---------------------------------------------------------------------------

# Capture stdout and stderr separately so error messages from ourpgrep.sh
# never get mixed into the PID list and accidentally passed to kill.
PIDS=$("$OURPGREP" "$PATTERN" 2>/tmp/ourpkill_err_$$)
PGREP_EXIT=$?

if [ "$PGREP_EXIT" -ne 0 ]; then
    # Check if ourpgrep wrote an actual error message
    if [ -s /tmp/ourpkill_err_$$ ]; then
        cat /tmp/ourpkill_err_$$ >&2
        rm -f /tmp/ourpkill_err_$$
        exit 1
    fi
    # No error message means no processes matched — exit silently (mirrors pkill)
    rm -f /tmp/ourpkill_err_$$
    exit 0
fi

rm -f /tmp/ourpkill_err_$$

# ---------------------------------------------------------------------------
# Exclude this script's own PID and its parent shell from the kill list.
# Without this, a pattern that appears in this script's own command line
# could cause ourpgrep to return ourpkill's PID, killing the calling shell.
# ---------------------------------------------------------------------------

SELF_PID=$$
PARENT_PID=$PPID

FILTERED_PIDS=""
for PID in $PIDS; do
    if [ "$PID" = "$SELF_PID" ] || [ "$PID" = "$PARENT_PID" ]; then
        continue
    fi
    FILTERED_PIDS="$FILTERED_PIDS $PID"
done

# If filtering removed everything, no real target processes — exit silently
if [ -z "$FILTERED_PIDS" ]; then
    exit 0
fi

# ---------------------------------------------------------------------------
# Send the signal to each matched PID
# ---------------------------------------------------------------------------

KILL_FAILED=0

for PID in $FILTERED_PIDS; do
    # Validate that the PID is actually a number before passing to kill
    if ! echo "$PID" | grep -qE '^[0-9]+$'; then
        echo "Error: ourpgrep.sh returned a non-numeric PID '$PID'" >&2
        KILL_FAILED=1
        continue
    fi

    kill -"$SIGNAL" "$PID" 2>/dev/null
    if [ "$?" -ne 0 ]; then
        echo "Error: failed to send signal $SIGNAL to PID $PID" >&2
        KILL_FAILED=1
    fi
done

exit "$KILL_FAILED"
