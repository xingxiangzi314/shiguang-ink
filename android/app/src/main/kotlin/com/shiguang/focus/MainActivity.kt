package com.shiguang.focus

import android.content.Context
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

open class MainActivity : FlutterActivity() {
    private var hapticChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        hapticChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.shiguang.focus/haptics").apply {
            setMethodCallHandler { call, result ->
                if (call.method != "vibrate") {
                    result.notImplemented()
                } else {
                    val kind = (call.arguments as? Map<*, *>)?.get("kind") as? String
                    Haptics.perform(applicationContext, kind)
                    result.success(null)
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        hapticChannel?.setMethodCallHandler(null)
        hapticChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}

object Haptics {
    @JvmStatic
    @Suppress("DEPRECATION")
    fun perform(context: Context, kind: String?) {
        if (kind != "selection" && kind != "light" && kind != "medium") return
        try {
            val vibrator = if (Build.VERSION.SDK_INT >= 31) {
                (context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
            } else {
                context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            }
            if (vibrator == null || !vibrator.hasVibrator()) return
            if (Build.VERSION.SDK_INT < 26) {
                vibrator.vibrate(10L)
                return
            }
            val effect = if (Build.VERSION.SDK_INT >= 29) {
                VibrationEffect.createPredefined(when (kind) {
                    "selection" -> VibrationEffect.EFFECT_TICK
                    "light" -> VibrationEffect.EFFECT_CLICK
                    else -> VibrationEffect.EFFECT_HEAVY_CLICK
                })
            } else {
                when (kind) {
                    "selection" -> VibrationEffect.createOneShot(8L, 70)
                    "light" -> VibrationEffect.createOneShot(12L, 110)
                    else -> VibrationEffect.createOneShot(18L, 160)
                }
            }
            if (Build.VERSION.SDK_INT >= 33) {
                val attrs = VibrationAttributes.Builder()
                    .setUsage(VibrationAttributes.USAGE_HARDWARE_FEEDBACK).build()
                vibrator.vibrate(effect, attrs)
            } else {
                vibrator.vibrate(effect)
            }
        } catch (error: RuntimeException) {
            Log.w("FocusHaptics", "Feedback unavailable", error)
        }
    }
}
