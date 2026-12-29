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
for name in ${*:-start map roads roads_drive1 roads_drive2 roads_turns roads_edge level level_steps streets minimap view_play drive alley traffic flow flow_odd flow60 flow60_odd chaos life life_east crowd crowd_cross crowd_push crowd_wreck work work_rides work_meals work_shift audio_mix audio_drive audio_tires audio_crash audio_break audio_city audio_life audio_sky}; do
	case $name in
		start|map|streets|minimap) suite $name -s tests/$name.gd & ;;
		# The other parts of view.gd need a screen.
		view_play) suite $name --fixed-fps 60 -s tests/view.gd -- profiles alive fair ruins debris & ;;
		roads) suite $name -s tests/roads.gd -- graph rays blocks edge broken & ;;
		roads_drive1) suite $name --fixed-fps 60 -s tests/roads.gd -- streets_1 & ;;
		roads_drive2) suite $name --fixed-fps 60 -s tests/roads.gd -- streets_2 & ;;
		roads_turns) suite $name --fixed-fps 60 -s tests/roads.gd -- turns & ;;
		roads_edge) suite $name --fixed-fps 60 -s tests/roads.gd -- escape & ;;
		level) suite $name -s tests/level.gd -- exits objects footing drawing masses & ;;
		level_steps) suite $name -s tests/level.gd -- steps & ;;
		crowd) suite $name --fixed-fps 60 -s tests/crowd.gd -- population routine & ;;
		crowd_cross) suite $name --fixed-fps 60 -s tests/crowd.gd -- crossings jump chain & ;;
		crowd_push) suite $name --fixed-fps 60 -s tests/crowd.gd -- sidewalks reverse cornered & ;;
		crowd_wreck) suite $name --fixed-fps 60 -s tests/crowd.gd -- weaving debris chase & ;;
		work) suite $name --fixed-fps 60 -s tests/work.gd -- offers rules screen & ;;
		work_rides) suite $name --fixed-fps 60 -s tests/work.gd -- boarding rides & ;;
		work_meals) suite $name --fixed-fps 60 -s tests/work.gd -- meals & ;;
		work_shift) suite $name --fixed-fps 60 -s tests/work.gd -- shift & ;;
		# Sounds end by the clock, so these run in real time.
		audio_mix) suite $name -s tests/audio.gd -- bank ground mixer pause & ;;
		audio_drive) suite $name -s tests/audio.gd -- drive & ;;
		audio_tires) suite $name -s tests/audio.gd -- tires & ;;
		audio_crash) suite $name -s tests/audio.gd -- crash roll & ;;
		audio_break) suite $name -s tests/audio.gd -- break & ;;
		audio_city) suite $name -s tests/audio.gd -- city & ;;
		audio_life) suite $name -s tests/audio.gd -- life & ;;
		audio_sky) suite $name -s tests/audio.gd -- weather & ;;
		flow_odd) suite $name --fixed-fps 60 -s tests/flow.gd -- --odd & ;;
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
