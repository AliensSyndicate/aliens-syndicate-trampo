#import <Foundation/Foundation.h>

#include "core/config/engine.h"
#include "core/object/class_db.h"

/**
 * Minimal iOS bridge exposing NSProcessInfo.thermalState to world/view/thermal_bridge.gd.
 * Singleton name: "TrampoThermal"
 *
 * Mapping matches TRAMPO's 0..3 scale directly:
 *   0 = NSProcessInfoThermalStateNominal
 *   1 = NSProcessInfoThermalStateFair
 *   2 = NSProcessInfoThermalStateSerious
 *   3 = NSProcessInfoThermalStateCritical
 */
class TrampoThermalIOS : public Object {
	GDCLASS(TrampoThermalIOS, Object);

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("getThermalHeadroom", "forecast_seconds"), &TrampoThermalIOS::get_thermal_headroom);
		ClassDB::bind_method(D_METHOD("getThermalLevel"), &TrampoThermalIOS::get_thermal_level);
		ClassDB::bind_method(D_METHOD("reportWorkDuration", "actual_ns", "target_ns"), &TrampoThermalIOS::report_work_duration);
		ClassDB::bind_method(D_METHOD("closeSession"), &TrampoThermalIOS::close_session);
	}

public:
	float get_thermal_headroom(int /*p_forecast_seconds*/) const {
		// iOS exposes discrete thermalState instead of continuous headroom.
		return -1.0f;
	}

	int get_thermal_level() const {
		NSProcessInfoThermalState state = [[NSProcessInfo processInfo] thermalState];
		switch (state) {
			case NSProcessInfoThermalStateNominal: return 0;
			case NSProcessInfoThermalStateFair: return 1;
			case NSProcessInfoThermalStateSerious: return 2;
			case NSProcessInfoThermalStateCritical: return 3;
			default: return 0;
		}
	}

	void report_work_duration(int64_t /*p_actual_ns*/, int64_t /*p_target_ns*/) const {}
	void close_session() const {}
};

static TrampoThermalIOS *g_trampo_thermal = nullptr;

void register_trampo_thermal_ios() {
	GDREGISTER_CLASS(TrampoThermalIOS);
	g_trampo_thermal = memnew(TrampoThermalIOS);
	Engine::get_singleton()->add_singleton(Engine::Singleton("TrampoThermal", g_trampo_thermal));
}

void unregister_trampo_thermal_ios() {
	if (g_trampo_thermal != nullptr) {
		Engine::get_singleton()->remove_singleton("TrampoThermal");
		memdelete(g_trampo_thermal);
		g_trampo_thermal = nullptr;
	}
}
