#!/bin/sh
# Runs every suite at the same time, each with its own time limit.
# Usage: tests/run.sh [suite ...]
cd "$(dirname "$0")/.."
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
crowd=""
suite() {
	name=$1; shift
	limit=75
	[ "$name" != room ] || limit=205
	[ "$name" != local ] || limit=145
	perl -e 'alarm shift; exec @ARGV' "$limit" tools/godot --headless "$@" >"$out/$name" 2>&1
	code=$?
	# A script error can leave a passing exit code behind.
	grep -q -E 'SCRIPT ERROR|^FAIL' "$out/$name" && code=1
	echo $code >"$out/$name.code"
}
for name in ${*:-start map roads roads_drive1 roads_drive2 roads_turns roads_edge roads_jumps level level_steps blocks blocks_scrape1 blocks_scrape2 blocks_scrape3 blocks_corners blocks_visits streets minimap view_play view_steady drive vehicles tow impacts clash garage controls hud hud_public alley traffic flow flow_odd flow60 flow60_odd chaos life life_east crowd crowd_cross crowd_push crowd_wreck crowd_slow places places_more work work_rides work_meals work_shift market match pilot local room net net_again audio_mix audio_drive audio_tires audio_crash audio_break audio_city audio_life audio_sky}; do
	case $name in
		tow) suite $name --fixed-fps 60 -s tests/tow.gd & ;;
		start|map|streets|minimap) suite $name -s tests/$name.gd & ;;
		# Eleven processes each: they wait for the others to end, and for one another.
		net|net_again|room) crowd="$crowd $name" ;;
		# The other parts of view.gd need a screen.
		view_play) suite $name --fixed-fps 60 -s tests/view.gd -- profiles alive fair ruins tunnel debris & ;;
		view_steady) suite $name --fixed-fps 60 -s tests/view.gd -- opening lean pace & ;;
		roads) suite $name -s tests/roads.gd -- graph rays blocks edge broken & ;;
		roads_drive1) suite $name --fixed-fps 60 -s tests/roads.gd -- streets_1 & ;;
		roads_drive2) suite $name --fixed-fps 60 -s tests/roads.gd -- streets_2 & ;;
		roads_turns) suite $name --fixed-fps 60 -s tests/roads.gd -- turns & ;;
		roads_edge) suite $name --fixed-fps 60 -s tests/roads.gd -- escape & ;;
		roads_jumps) suite $name --fixed-fps 60 -s tests/roads.gd -- jumps dives & ;;
		level) suite $name -s tests/level.gd -- exits objects footing drawing masses & ;;
		level_steps) suite $name -s tests/level.gd -- steps & ;;
		blocks) suite $name -s tests/blocks.gd -- planned openings seen roofs & ;;
		blocks_scrape1) suite $name --fixed-fps 60 -s tests/blocks.gd -- scrape_1 & ;;
		blocks_scrape2) suite $name --fixed-fps 60 -s tests/blocks.gd -- scrape_2 & ;;
		blocks_scrape3) suite $name --fixed-fps 60 -s tests/blocks.gd -- scrape_3 & ;;
		blocks_visits) suite $name --fixed-fps 60 -s tests/blocks.gd -- visits sunk & ;;
		blocks_corners) suite $name --fixed-fps 60 -s tests/blocks.gd -- corners & ;;
		crowd) suite $name --fixed-fps 60 -s tests/crowd.gd -- population routine space distance untouched & ;;
		crowd_cross) suite $name --fixed-fps 60 -s tests/crowd.gd -- crossings jump chain & ;;
		crowd_push) suite $name --fixed-fps 60 -s tests/crowd.gd -- sidewalks reverse cornered & ;;
		crowd_wreck) suite $name --fixed-fps 60 -s tests/crowd.gd -- weaving debris chase & ;;
		# As on a slow phone, which takes two steps of the match for each picture.
		crowd_slow) STEPS=2 suite $name --fixed-fps 60 -s tests/crowd.gd -- crossings sidewalks weaving & ;;
		work) suite $name --fixed-fps 60 -s tests/work.gd -- offers rules screen & ;;
		work_rides) suite $name --fixed-fps 60 -s tests/work.gd -- boarding rides & ;;
		work_meals) suite $name --fixed-fps 60 -s tests/work.gd -- meals parcels & ;;
		work_shift) suite $name --fixed-fps 60 -s tests/work.gd -- shift & ;;
		# Sounds end by the clock, so these run in real time.
		hud_public) suite $name -s tests/hud.gd -- --production & ;;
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
		# The squares, Rua 25 de Março and the shops.
		places) suite $name --fixed-fps 60 -s tests/places.gd -- map se marco paulista & ;;
		places_more) suite $name --fixed-fps 60 -s tests/places.gd -- republica comum & ;;
		*) suite $name --fixed-fps 60 -s tests/$name.gd & ;;
	esac
done
wait
for name in $crowd; do
	case $name in
		net) suite net -s tests/net.gd ;;
		room) suite room -s tests/room.gd ;;
		net_again) suite net_again -s tests/net.gd -- again ;;
	esac
done
failed=0
for code in "$out"/*.code; do
	name=$(basename "$code" .code)
	if [ "$(cat "$code")" = 0 ]; then echo "ok   $name"; else failed=1; echo "FAIL $name (exit $(cat "$code"))"; fi
	[ "$(cat "$code")" = 0 ] && [ -z "$VERBOSE" ] || grep -v -E '^$|Godot Engine|database|^\[perf\]' "$out/$name" | head -60 | cut -c1-220
done
exit $failed
