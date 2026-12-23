#!/bin/bash
# launch_log.sh <bundle-id> <executable> [seconds]: launch an app while capturing syslog, then print the
# compat library's failed-type-name lines, the process state and the newest crash.
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
PHONE="$ROOT/local/takeover/phone"
BUNDLE=$1 EXE=$2 WAIT=${3:-25}
LOG=/tmp/syslog-$EXE.txt
before=$("$PHONE" "ls -t /var/mobile/Library/Logs/CrashReporter/ | grep '^$EXE-' | head -1")
idevicesyslog > "$LOG" 2>&1 &
pid=$!
sleep 2
"$PHONE" "sh /private/var/tmp/i16ui.sh wake; sleep 3; sh /private/var/tmp/i16ui.sh wake; sleep 1; killall '$EXE' 2>/dev/null; sleep 1; uiopen --bundleid $BUNDLE" >/dev/null 2>&1
sleep "$WAIT"
kill $pid 2>/dev/null
echo "alive: $("$PHONE" "ps -A -o comm | grep -F '.app/$EXE' | head -1")"
grep -E "$EXE(\(|\[)" "$LOG" | grep 'encore:' | cut -c1-600 | head -20
grep -E "dyld|Library not loaded|Symbol not found" "$LOG" | grep -i "$EXE" | cut -c1-400 | head -5
after=$("$PHONE" "ls -t /var/mobile/Library/Logs/CrashReporter/ | grep '^$EXE-' | head -1")
[ "$after" != "$before" ] && echo "new crash: $after"
exit 0
