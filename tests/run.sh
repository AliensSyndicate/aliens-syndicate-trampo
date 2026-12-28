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
for name in ${*:-start map streets minimap drive alley traffic flow flow60 flow60_odd chaos life life_east crowd crowd_push crowd_wreck audio_mix audio_drive audio_tires audio_crash audio_break audio_city audio_life audio_sky}; do
	case $name in
		start|map|streets|minimap) suite $name -s tests/$name.gd & ;;
		crowd) suite $name --fixed-fps 60 -s tests/crowd.gd -- population routine crossings jump chain & ;;
		crowd_push) suite $name --fixed-fps 60 -s tests/crowd.gd -- sidewalks reverse cornered & ;;
		crowd_wreck) suite $name --fixed-fps 60 -s tests/crowd.gd -- weaving debris chase & ;;
		# Sounds end by the clock, so these run in real time.
		audio_mix) suite $name -s tests/audio.gd -- bank ground mixer pause & ;;
		audio_drive) suite $name -s tests/audio.gd -- drive & ;;
		audio_tires) suite $name -s tests/audio.gd -- tires & ;;
		audio_crash) suite $name -s tests/audio.gd -- crash roll & ;;
		audio_break) suite $name -s tests/audio.gd -- break & ;;
		audio_city) suite $name -s tests/audio.gd -- city & ;;
		audio_life) suite $name -s tests/audio.gd -- life & ;;
		audio_sky) suite $name -s tests/audio.gd -- weather & ;;
		flow60) suite $name --fixed-fps 60 -s tests/flow.gd -- --60 & ;;
		flow60_odd) suite $name --fixed-fps 60 -s tests/flow.gd -- --60 --odd & ;;
		# The real map, driven through in four places.
		life) suite $name --fixed-fps 60 -s tests/life.gd -- start paulista centro & ;;
		life_east) suite $name --fixed-fps 60 -s tests/life.gd -- se baixada & ;;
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
