package com.rodrigoandreaza.smashot

import android.content.Context
import com.rodrigoandreaza.smashot.core.EngineSettings

/** Preferências guardadas no aparelho (as mesmas chaves do app de iPhone). */
class Prefs(context: Context) {
    private val sp = context.getSharedPreferences("smashot", Context.MODE_PRIVATE)

    var showHUD: Boolean
        get() = sp.getBoolean("showHUD", false)
        set(v) = sp.edit().putBoolean("showHUD", v).apply()

    var showSkeleton: Boolean
        get() = sp.getBoolean("showSkeleton", false)
        set(v) = sp.edit().putBoolean("showSkeleton", v).apply()

    var keepCount: Int
        get() = sp.getInt("keepCount", 30)
        set(v) = sp.edit().putInt("keepCount", v).apply()

    var autoClean: Boolean
        get() = sp.getBoolean("autoClean", true)
        set(v) = sp.edit().putBoolean("autoClean", v).apply()

    var unlocked: Boolean
        get() = sp.getBoolean("smashotUnlocked", false)
        set(v) = sp.edit().putBoolean("smashotUnlocked", v).apply()

    var settings: EngineSettings
        get() = EngineSettings(
            baseThreshold = sp.getFloat("baseThreshold", 0.62f).toDouble(),
            actionSensitivity = sp.getFloat("actionSensitivity", 1f).toDouble(),
            shutter = sp.getFloat("shutter", 1f / 1000f).toDouble(),
            burstCount = sp.getInt("burstCount", 3),
        )
        set(v) = sp.edit()
            .putFloat("baseThreshold", v.baseThreshold.toFloat())
            .putFloat("actionSensitivity", v.actionSensitivity.toFloat())
            .putFloat("shutter", v.shutter.toFloat())
            .putInt("burstCount", v.burstCount)
            .apply()
}
