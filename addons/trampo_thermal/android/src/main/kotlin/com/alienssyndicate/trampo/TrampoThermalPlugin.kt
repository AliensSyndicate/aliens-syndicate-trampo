package com.alienssyndicate.trampo

import android.app.Activity
import android.content.Context
import android.os.Build
import android.os.PerformanceHintManager
import android.os.PowerManager
import android.os.Process
import org.godotengine.godot.Godot
import org.godotengine.godot.plugin.GodotPlugin
import org.godotengine.godot.plugin.UsedByGodot

/**
 * Godot 4 Android plugin exposing ADPF thermal headroom and Performance Hint API
 * to world/view/thermal_bridge.gd.
 *
 * Singleton name: "TrampoThermal"
 */
class TrampoThermalPlugin(godot: Godot) : GodotPlugin(godot) {

    private var powerManager: PowerManager? = null
    private var hintManager: PerformanceHintManager? = null
    private var hintSession: PerformanceHintManager.Session? = null
    private var currentTargetNanos: Long = 0L

    override fun getPluginName(): String = "TrampoThermal"

    @Deprecated("Deprecated in Java")
    override fun getPluginMethods(): MutableList<String> = mutableListOf(
        "getThermalHeadroom",
        "getThermalLevel",
        "reportWorkDuration",
        "closeSession"
    )

    override fun onMainCreate(activity: Activity?): android.view.View? {
        powerManager = activity?.getSystemService(Context.POWER_SERVICE) as? PowerManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            hintManager = activity?.getSystemService(Context.PERFORMANCE_HINT_SERVICE) as? PerformanceHintManager
        }
        return null
    }

    /**
     * Returns predicted thermal headroom in [0.0, 1.0+] for [forecastSeconds] ahead
     * (API 30+), or -1.0f if unavailable on this device/OS version.
     */
    @UsedByGodot
    fun getThermalHeadroom(forecastSeconds: Int): Float {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return -1.0f
        val pm = powerManager ?: return -1.0f
        return try {
            val value = pm.getThermalHeadroom(forecastSeconds)
            if (value.isNaN() || value < 0.0f) -1.0f else value
        } catch (_: Throwable) {
            -1.0f
        }
    }

    /**
     * Fallback discrete thermal level mapped to TRAMPO's 0..3 scale (API 29+):
     *   0 = nominal, 1 = fair (light/moderate), 2 = serious (severe), 3 = critical+
     */
    @UsedByGodot
    fun getThermalLevel(): Int {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return 0
        val pm = powerManager ?: return 0
        return try {
            when (pm.currentThermalStatus) {
                PowerManager.THERMAL_STATUS_NONE -> 0
                PowerManager.THERMAL_STATUS_LIGHT,
                PowerManager.THERMAL_STATUS_MODERATE -> 1
                PowerManager.THERMAL_STATUS_SEVERE -> 2
                PowerManager.THERMAL_STATUS_CRITICAL,
                PowerManager.THERMAL_STATUS_EMERGENCY,
                PowerManager.THERMAL_STATUS_SHUTDOWN -> 3
                else -> 0
            }
        } catch (_: Throwable) {
            0
        }
    }

    /**
     * Reports actual per-frame work duration (ns) and target frame budget (ns)
     * to Android's ADPF PerformanceHintManager (API 31+).
     */
    @UsedByGodot
    fun reportWorkDuration(actualNanos: Long, targetNanos: Long) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        if (actualNanos <= 0L || targetNanos <= 0L) return
        val hm = hintManager ?: return
        try {
            var session = hintSession
            if (session == null) {
                val tids = intArrayOf(Process.myTid())
                session = hm.createHintSession(tids, targetNanos)
                hintSession = session
                currentTargetNanos = targetNanos
            } else if (targetNanos != currentTargetNanos) {
                session.updateTargetWorkDuration(targetNanos)
                currentTargetNanos = targetNanos
            }
            session?.reportActualWorkDuration(actualNanos)
        } catch (_: Throwable) {
            // Device may refuse hint sessions in power-save or virtualized environments.
        }
    }

    @UsedByGodot
    fun closeSession() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            try {
                hintSession?.close()
            } catch (_: Throwable) {
            }
        }
        hintSession = null
        currentTargetNanos = 0L
    }

    override fun onMainDestroy() {
        closeSession()
        powerManager = null
        hintManager = null
    }
}
