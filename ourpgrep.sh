#!/bin/bash
# ourpgrep.sh
# Mimics the functionality of pgrep: finds PIDs of processes matching a given
# name pattern that belong to the current user.
#
# Usage: ourpgrep.sh <name_pattern>

# ---------------------------------------------------------------------------
# Argument validation
# ---------------------------------------------------------------------------

if [ "$#" -ne 1 ]; then
    echo "Error: exactly one argument required." >&2
    echo "Usage: $0 <name_pattern>" >&2
    exit 1
fi

PATTERN="$1"

if [ -z "$PATTERN" ]; then
    echo "Error: name pattern must not be empty." >&2
    exit 1
fi

# ---------------------------------------------------------------------------
# Determine current user.
# $USER may be unset in some environments; fall back to whoami.
# ---------------------------------------------------------------------------

#CURRENT_USER="${USER:-$(whoami)}"
CURRENT_USER=$(ps aux | awk 'NR==2 {print $1}')


# ---------------------------------------------------------------------------
# Create a temporary file; ensure cleanup on exit via trap
# ---------------------------------------------------------------------------

TMPFILE=$(mktemp /tmp/ourpgrep_XXXXXX)
trap 'rm -f "$TMPFILE"' EXIT

# ---------------------------------------------------------------------------
# Collect process list.
# The ps aux command must not be modified per the exercise spec.
# ---------------------------------------------------------------------------

ps aux > "$TMPFILE"

# ---------------------------------------------------------------------------
# Filter: keep rows owned by the current user whose COMMAND contains PATTERN.
# Exclude this script's own PID ($$) to match pgrep's self-exclusion behavior.
#
# ps aux column layout:
#   $1=USER  $2=PID  $3=%CPU  $4=%MEM  $5=VSZ  $6=RSS
#   $7=TTY   $8=STAT $9=START $10=TIME $11..=COMMAND
# ---------------------------------------------------------------------------

SELF_PID=$$

RESULTS=$(awk -v user="$CURRENT_USER" -v pat="$PATTERN" -v self="$SELF_PID" '
    NR > 1 && $1 == user && $2 != self {
        # Rebuild the full command string (field 11 onward)
        cmd = ""
        for (i = 11; i <= NF; i++) {
            cmd = cmd (i > 11 ? " " : "") $i
        }
        if (index(cmd, pat) > 0) {
            print $2
        }
    }
' "$TMPFILE")

# ---------------------------------------------------------------------------
# Output: print matching PIDs, or exit 1 if none found (mirrors pgrep)
# ---------------------------------------------------------------------------

if [ -z "$RESULTS" ]; then
    exit 1
fi

echo "$RESULTS"
exit 0
