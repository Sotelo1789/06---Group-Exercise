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
        # Only the pattern was supplied; no signal flag
        PATTERN="$1"
        ;;
    2)
        # Both signal and pattern supplied
        # Validate that the first argument looks like -<number>
        if echo "$1" | grep -qE '^-[0-9]+$'; then
            # Strip the leading '-' to get the numeric signal value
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

# Reject empty pattern
if [ -z "$PATTERN" ]; then
    echo "Error: name pattern must not be empty." >&2
    exit 1
fi

# Validate that the signal number is a positive integer
if ! echo "$SIGNAL" | grep -qE '^[0-9]+$'; then
    echo "Error: signal must be a non-negative integer, got '$SIGNAL'" >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# Find matching PIDs via ourpgrep.sh
# ---------------------------------------------------------------------------

PIDS=$("$OURPGREP" "$PATTERN" 2>&1)
PGREP_EXIT=$?

if [ "$PGREP_EXIT" -ne 0 ]; then
    # ourpgrep.sh exits with 1 when no processes are found (mirrors pgrep)
    # Forward any actual error messages; stay silent for "no match" case
    # (ourpgrep.sh writes real errors to stderr; an exit of 1 with no output
    #  simply means no matching processes were found — nothing to kill.)
    if [ -n "$PIDS" ]; then
        # There was an error message from ourpgrep.sh — propagate it
        echo "$PIDS" >&2
        exit 1
    fi
    # No processes matched — exit silently, consistent with pkill behaviour
    exit 0
fi

# ---------------------------------------------------------------------------
# Send the signal to each matched PID
# ---------------------------------------------------------------------------

# Iterate over PIDs and kill each one.
# Output nothing on success (consistent with pkill's quiet behaviour).
KILL_FAILED=0

for PID in $PIDS; do
    # Validate that what ourpgrep returned is actually a number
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
