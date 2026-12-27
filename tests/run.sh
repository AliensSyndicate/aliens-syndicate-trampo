#!/bin/sh
# Runs every suite at the same time, each with its own time limit.
# Usage: tests/run.sh [suite ...]
cd "$(dirname "$0")/.."
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
suite() {
	name=$1; shift
	perl -e 'alarm 75; exec @ARGV' tools/godot --headless "$@" >"$out/$name" 2>&1
	code=$?
	# A script error can leave a passing exit code behind.
	grep -q -E 'SCRIPT ERROR|^FAIL' "$out/$name" && code=1
	echo $code >"$out/$name.code"
}
for name in ${*:-start map drive traffic flow flow60 chaos}; do
	case $name in
		start|map) suite $name -s tests/$name.gd & ;;
		flow60) suite $name --fixed-fps 60 -s tests/flow.gd -- --60 & ;;
		*) suite $name --fixed-fps 60 -s tests/$name.gd & ;;
	esac
done
wait
failed=0
for code in "$out"/*.code; do
	name=$(basename "$code" .code)
	if [ "$(cat "$code")" = 0 ]; then echo "ok   $name"; else failed=1; echo "FAIL $name (exit $(cat "$code"))"; fi
	[ "$(cat "$code")" = 0 ] && [ -z "$VERBOSE" ] || grep -v -E '^$|Godot Engine|database|^\[perf\]' "$out/$name" | head -60 | cut -c1-220
done
exit $failed
