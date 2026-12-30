#!/bin/sh
# Runs the suites on the phone connected by USB, one after the other, inside the
# app that is already installed there ("Android Local").
# Usage: tests/phone.sh [suite ...]
# VERBOSE=1 shows every check. REAL=1 draws the city and runs at the speed of the clock,
# to watch a suite or to measure: then the [perf] lines are shown too.
cd "$(dirname "$0")/.."
app=org.godotengine.trampo.local
adb=$(command -v adb || echo "$HOME/Library/Android/sdk/platform-tools/adb")
out=$(mktemp -d)
"$adb" start-server >/dev/null 2>&1
"$adb" get-state >/dev/null 2>&1 || { echo "no phone connected"; exit 2; }
clean() { "$adb" shell run-as $app rm -f files/tests.cfg; "$adb" shell am force-stop $app; rm -rf "$out"; }
trap clean EXIT
trap 'exit 1' INT TERM
failed=0
# suite <name> <class> <quick> <seconds> [part ...]
suite() {
	name=$1; class=$2; quick=${REAL:+false}; quick=${quick:-$3}; limit=$4; shift 4
	"$adb" shell am force-stop $app
	"$adb" logcat -c
	printf '[application]\nrun/main_loop_type="%s"\nrun/main_scene="res://tests/blank.tscn"\n[autoload]\nPhone="*res://tests/phone.gd"\n[tests]\nparts="%s"\nquick=%s\n' "$class" "$*" "$quick" >"$out/cfg"
	"$adb" shell "run-as $app sh -c 'mkdir -p files; cat > files/tests.cfg'" <"$out/cfg"
	"$adb" shell monkey -p $app -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
	began=$(date +%s)
	while sleep 1; do
		"$adb" logcat -d -v raw -s godot:V >"$out/log" 2>/dev/null
		grep -q -E 'SUITE ends|Failed to load script "res://tests/' "$out/log" && break
		[ $(($(date +%s)-began)) -gt "$limit" ] && break
	done
	took=$(($(date +%s)-began))
	# The map counts its own checks.
	good=$(($(grep -c '^PASS' "$out/log")+$(sed -n 's/^\[city\] \([0-9]*\) checks, 0 failures.*/\1/p' "$out/log" | grep . || echo 0)))
	why=""
	grep -q 'SUITE begins' "$out/log" || why="did not start"
	grep -q 'SUITE ends' "$out/log" || why="${why:-did not finish}"
	grep -q -E 'SCRIPT ERROR|^FAIL' "$out/log" && why="failed"
	grep -q 'Failed to load script "res://tests/' "$out/log" && why="does not compile"
	[ "$good" -gt 0 ] || why="${why:-checked nothing}"
	if [ -z "$why" ]; then echo "ok   $name ($good checks, $took s)"; else failed=1; echo "FAIL $name: $why ($good checks, $took s)"; fi
	[ -z "$REAL" ] || grep '^\[perf\]' "$out/log"
	grep '^\[bench\]' "$out/log"
	[ -z "$why" ] && [ -z "$VERBOSE" ] || grep -v -E '^$|Godot Engine|database|^\[perf\]' "$out/log" | tail -60 | cut -c1-240
}
for name in ${*:-start map roads roads_drive1 roads_drive2 roads_turns roads_edge roads_jumps level level_steps blocks blocks_scrape1 blocks_scrape2 blocks_scrape3 blocks_corners blocks_visits streets minimap view view_look view_play view_steady drive vehicles impacts clash garage controls local alley traffic flow flow_odd flow60 flow60_odd chaos life life_east crowd crowd_cross crowd_push crowd_wreck places places_more market work work_board work_rides work_meals work_shift audio_mix audio_drive audio_tires audio_crash audio_break audio_city audio_life audio_sky}; do
	case $name in
		start) suite $name TestStart false 60 ;;
		map) suite $name TestMap false 90 ;;
		roads) suite $name TestRoads false 200 graph rays blocks edge broken ;;
		roads_drive1) suite $name TestRoads true 300 streets_1 ;;
		roads_drive2) suite $name TestRoads true 300 streets_2 ;;
		roads_turns) suite $name TestRoads true 300 turns ;;
		roads_edge) suite $name TestRoads true 300 escape ;;
		roads_jumps) suite $name TestRoads true 120 jumps dives ;;
		level) suite $name TestLevel false 200 exits objects footing drawing masses ;;
		level_steps) suite $name TestLevel false 200 steps ;;
		blocks) suite $name TestBlocks false 200 planned openings seen roofs ;;
		blocks_scrape1|blocks_scrape2|blocks_scrape3) suite $name TestBlocks true 400 scrape_${name#blocks_scrape} ;;
		blocks_corners) suite $name TestBlocks true 400 corners ;;
		blocks_visits) suite $name TestBlocks true 200 visits sunk ;;
		streets) suite $name TestStreets false 120 ;;
		# A match of ten: the phone, over Wi-Fi, and nine players and the server here.
		# net_long: a whole match of ten minutes.
		net|net_long)
			minutes=""; limit=160
			[ $name = net_long ] && minutes="minutes=10" && limit=800
			here=$(ipconfig getifaddr en0 || ipconfig getifaddr en1)
			tools/godot --headless -s tests/net.gd -- phone $minutes >"$out/net_here" 2>&1 &
			ours=$!
			mkdir -p build/net; touch build/net/.gdignore
			"$adb" shell run-as $app rm -rf files/net
			(sleep "${SHOT:-34}"; "$adb" exec-out screencap -p >build/net/celular.png) &
			suite $name TestNet false $limit role=bot n=0 phone port=7791 $minutes address="$here"
			grep '^INFO' "$out/log"
			"$adb" exec-out run-as $app cat files/net/bot0 >"$out/bot0" && mv "$out/bot0" build/net/bot0
			wait $ours || failed=1
			grep -E '^PASS|^FAIL|^INFO|SCRIPT ERROR' "$out/net_here" | cut -c1-240 ;;
		# Not a check: pictures of the network, for people to look at. They stay out of git.
		views)
			suite $name TestViews false 120
			mkdir -p build/views; touch build/views/.gdignore
			for file in $("$adb" shell run-as $app ls files/views 2>/dev/null | tr -d '\r'); do
				"$adb" exec-out run-as $app cat "files/views/$file" >"build/views/$file"
			done ;;
		# Not a check either: what the heaviest places cost. BENCH holds scenes and variants.
		bench)
			# The echo ends the loop on the phone when the cable end of it is closed.
			"$adb" shell "run-as $app sh -c 'mkdir -p files; while cat /sys/kernel/gpu/gpu_clock >files/clock && echo; do sleep 0.1; done'" >/dev/null 2>&1 &
			clock=$!
			suite $name TestBench false 900 $BENCH
			kill $clock ;;
		minimap) suite $name TestMinimap false 90 ;;
		local) suite $name TestLocal false 200 ;;
		view) suite $name TestView false 400 streaming ranges ;;
		view_look)
			suite $name TestView false 400 occluders holes
			mkdir -p build/views; touch build/views/.gdignore
			for file in $("$adb" shell run-as $app ls files/views 2>/dev/null | tr -d '\r' | grep -E '^(occluded|hole)_'); do
				"$adb" exec-out run-as $app cat "files/views/$file" >"build/views/$file"
			done ;;
		view_play) suite $name TestView true 400 profiles alive fair ruins tunnel debris ;;
		view_steady) suite $name TestView false 200 opening lean pace panel ;;
		drive) suite $name TestDrive true 240 ;;
		alley) suite $name TestAlley true 240 ;;
		market) suite $name TestMarket true 120 ;;
		vehicles) suite $name TestVehicles true 240 ;;
		impacts) suite $name TestImpacts true 240 ;;
		clash) suite $name TestClash true 240 ;;
		garage) suite $name TestGarage true 240 ;;
		controls) suite $name TestControls true 240 ;;
		traffic) suite $name TestTraffic true 240 ;;
		chaos) suite $name TestChaos true 420 ;;
		flow) suite $name TestFlow true 300 ;;
		flow_odd) suite $name TestFlow true 300 --odd ;;
		flow60) suite $name TestFlow true 300 --60 ;;
		flow60_odd) suite $name TestFlow true 300 --60 --odd ;;
		life) suite $name TestLife true 300 start paulista centro ;;
		life_east) suite $name TestLife true 300 se baixada ;;
		crowd) suite $name TestCrowd true 300 population routine distance untouched ;;
		crowd_cross) suite $name TestCrowd true 300 crossings jump chain ;;
		crowd_push) suite $name TestCrowd true 300 sidewalks reverse cornered ;;
		crowd_wreck) suite $name TestCrowd true 300 weaving debris chase ;;
		# In real time: on the fast clock the crowd is dealt only once in many steps.
		places) suite $name TestPlaces false 300 map se marco paulista ;;
		places_more) suite $name TestPlaces false 300 republica comum ;;
		work) suite $name TestWork true 300 offers rules screen ;;
		work_board) suite $name TestWork true 300 boarding ;;
		work_rides) suite $name TestWork true 300 rides ;;
		work_meals) suite $name TestWork true 300 meals parcels ;;
		work_shift) suite $name TestWork true 400 shift ;;
		# Sounds end by the clock, so these run in real time.
		voices) suite $name TestVoices false 120 ;;
		audio_mix) suite $name TestAudio false 150 bank ground mixer pause ;;
		audio_drive|audio_tires|audio_break|audio_city|audio_life) suite $name TestAudio false 150 ${name#audio_} ;;
		audio_crash) suite $name TestAudio false 150 crash roll ;;
		audio_sky) suite $name TestAudio false 150 weather ;;
		*) echo "no suite called $name"; failed=1 ;;
	esac
done
exit $failed
