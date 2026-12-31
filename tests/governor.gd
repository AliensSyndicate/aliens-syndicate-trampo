extends SceneTree
## Unit tests for Phase 2 PerformanceGovernor, display-divisible Pace tiers,
## OS thermal gating, and ShaderPrewarm asset validity.

const PerformanceGovernor = preload("../world/view/governor.gd")
const ShaderPrewarm = preload("../world/view/prewarm.gd")
const ThermalBridge = preload("../world/view/thermal_bridge.gd")
const Pace = preload("../world/view/pace.gd")
const Profile = preload("../world/view/profile.gd")

class MockThermalSingleton:
	extends RefCounted
	var headroom := -1.0
	var discrete_level := 0
	var last_actual_ns := 0
	var last_target_ns := 0
	var closed := false
	func getThermalHeadroom(_seconds: int) -> float:
		return headroom
	func getThermalLevel() -> int:
		return discrete_level
	func reportWorkDuration(actual_ns: int, target_ns: int) -> void:
		last_actual_ns = actual_ns
		last_target_ns = target_ns
	func closeSession() -> void:
		closed = true

var failures := 0

func check(ok: bool, label: String, detail: Variant = null) -> void:
	if ok:
		print("PASS %s%s" % [label, "" if detail == null else " %s" % [detail]])
	else:
		failures += 1
		print("FAIL %s%s" % [label, "" if detail == null else " %s" % [detail]])

func _init() -> void:
	var gov := PerformanceGovernor.new()
	var high: Profile = load("res://world/view/profiles/high.tres")
	gov.configure(high)
	var s0 := gov.state()
	check(gov.level == 0 and is_equal_approx(s0.resolution, 0.9) and s0.fxaa and s0.glow, "level 0 preserves high profile", s0)

	# Single slow window must NOT step down
	for i in 160:
		gov.sample(1.0 / 60.0, 15.5, 60)
	check(gov.level == 0, "hysteresis ignores single slow window", gov.level)

	# Sustained overload steps down level 1 (DRS -0.05 only)
	for i in 200:
		gov.sample(1.0 / 60.0, 15.5, 60)
	var s1 := gov.state()
	check(gov.level == 1 and is_equal_approx(s1.resolution, 0.85) and s1.fxaa and s1.glow, "level 1 trims DRS 0.05 first", s1)

	# Push through cooldown to level 2 (FXAA off)
	for i in 550:
		gov.sample(1.0 / 60.0, 15.5, 60)
	var s2 := gov.state()
	check(gov.level >= 2 and not s2.fxaa, "level >= 2 disables FXAA before glow/shadows", s2)

	# Thermal serious immediately jumps to >= 3 (glow off, hard shadows, 75% dist)
	gov.configure(high)
	var forced := gov.set_thermal_level(2)
	var st := gov.state()
	check(forced and gov.level == 3 and not st.glow and st.shadow_soft == 0, "thermal serious jumps to level 3", st)

	# Cannot recover while thermal_level >= 2
	for i in 1500:
		gov.sample(1.0 / 60.0, 7.0, 60)
	check(gov.level == 3, "thermal serious blocks quality recovery", gov.level)

	# Once cool (thermal_level <= 1), sustained headroom recovers smoothly
	gov.set_thermal_level(0)
	for i in 1500:
		gov.sample(1.0 / 60.0, 7.0, 60)
	check(gov.level < 3, "cooling down allows recovery", gov.level)

	# Critical jumps straight to max level 5 (blob shadows only)
	gov.set_thermal_level(3)
	var sc := gov.state()
	check(gov.level == 5 and sc.shadow_dist == 0.0 and sc.resolution >= 0.50, "thermal critical hits level 5 safely", sc)

	# Medium resolution floor never drops below 0.50
	var low: Profile = load("res://world/view/profiles/low.tres")
	gov.configure(low)
	gov.set_thermal_level(3)
	check(is_equal_approx(gov.state().resolution, 0.50), "DRS never drops below 0.50 floor", gov.state().resolution)

	# Display-divisible FPS tiers
	check(Pace.display_tiers(60.0) == [60, 30], "60 Hz tiers", Pace.display_tiers(60.0))
	check(Pace.display_tiers(90.0) == [60, 45, 30], "90 Hz tiers", Pace.display_tiers(90.0))
	check(Pace.display_tiers(120.0) == [60, 40, 30], "120 Hz tiers", Pace.display_tiers(120.0))

	# Thermal gating in Pace blocks reckless 30->60 retry
	var p := Pace.new()
	p.set_process(false)
	p.tiers = Pace.display_tiers(120.0)
	p.take(60)
	# 4.0s warmup + 3 windows of 2.0s at 40 FPS (= 10s+)
	for i in 520:
		p.note(1.0 / 40.0)
	check(p.rate == 40, "120 Hz device steps 60 -> 40 cleanly", p.rate)
	for i in 300:
		p.note(1.0 / 30.0)
	check(p.rate == 30, "120 Hz device steps 40 -> 30 cleanly", p.rate)
	p.thermal_level = 2
	# Well beyond even LONGEST (480s) at 30 FPS (16000 frames = 533s)
	for i in 16000:
		p.note(1.0 / 30.0)
	check(p.rate == 30, "pace does not jump back up while thermally serious", p.rate)
	p.thermal_level = 0
	for i in 16000:
		if p.rate != 30:
			break
		p.note(1.0 / 30.0)
	check(p.rate == 40, "pace steps up 30 -> 40 once cooled", p.rate)
	for i in 22000:
		if p.rate != 40:
			break
		p.note(1.0 / 40.0)
	check(p.rate == 60, "pace steps up 40 -> 60 once 40 holds", p.rate)
	p.free()

	# Prewarm shaders all exist and load cleanly
	var missing: Array[String] = []
	for path: String in ShaderPrewarm.SHADERS:
		if not ResourceLoader.exists(path) or not (load(path) is Shader):
			missing.append(path)
	check(missing.is_empty(), "all ShaderPrewarm shaders exist and load", missing)

	# ThermalBridge (Android ADPF headroom + iOS discrete fallback + hint forwarding)
	check(ThermalBridge.level_from_headroom(0.50) == 0, "headroom 0.50 -> nominal")
	check(ThermalBridge.level_from_headroom(0.72) == 1, "headroom 0.72 -> fair")
	check(ThermalBridge.level_from_headroom(0.88) == 2, "headroom 0.88 -> serious")
	check(ThermalBridge.level_from_headroom(0.97) == 3, "headroom 0.97 -> critical")
	var mock := MockThermalSingleton.new()
	var bridge := ThermalBridge.new(mock)
	check(bridge.is_available(), "ThermalBridge binds mock native singleton")
	mock.headroom = 0.90
	var changed_early := bridge.tick(0.5)
	check(not changed_early and bridge.level == 0, "ThermalBridge respects 2.5 s poll interval")
	var changed_hr := false
	for i in 10:
		if bridge.tick(0.3):
			changed_hr = true
	check(changed_hr and bridge.level == 2, "ThermalBridge maps ADPF headroom 0.90 -> serious", bridge.level)
	# iOS fallback: headroom == -1.0 delegates to discrete getThermalLevel()
	mock.headroom = -1.0
	mock.discrete_level = 3
	var changed_ios := false
	for i in 10:
		if bridge.tick(0.3):
			changed_ios = true
	check(changed_ios and bridge.level == 3, "ThermalBridge falls back to discrete level on iOS", bridge.level)
	bridge.report_frame_work(12.5, 60)
	check(mock.last_actual_ns == 12500000 and mock.last_target_ns == 16666666, "ADPF forwards work & target durations in ns", [mock.last_actual_ns, mock.last_target_ns])
	bridge.close()
	check(mock.closed and not bridge.is_available(), "ThermalBridge closes session cleanly")

	# Default no-plugin bridge stays safe at level 0
	var empty_bridge := ThermalBridge.new()
	check(not empty_bridge.tick(0.5) and empty_bridge.level == 0, "ThermalBridge no-ops cleanly without plugin")

	quit(int(failures > 0))
