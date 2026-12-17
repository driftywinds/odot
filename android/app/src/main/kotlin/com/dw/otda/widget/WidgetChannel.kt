package com.dw.otda.widget

import android.content.Context
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * One native call replaces the per-key home_widget saves for a snapshot push:
 * every key is written in a single SharedPreferences commit, then every widget
 * is redrawn directly in this process instead of waiting for an APPWIDGET_UPDATE
 * broadcast. Registered in every Flutter activity the widget can open; the
 * background isolates keep home_widget's channel and its per-key fallback.
 */
internal object WidgetChannel {
    const val CHANNEL = "com.dw.odot/widget"

    fun register(engine: FlutterEngine, context: Context) {
        val appContext = context.applicationContext
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveSnapshots" -> {
                        val strings: Map<*, *> = call.argument<Map<*, *>>("strings") ?: emptyMap<Any?, Any?>()
                        val bools: Map<*, *> = call.argument<Map<*, *>>("bools") ?: emptyMap<Any?, Any?>()
                        val saved = runCatching {
                            val editor = widgetPrefs(appContext).edit()
                            for ((key, value) in strings) {
                                if (key is String && value is String) editor.putString(key, value)
                            }
                            for ((key, value) in bools) {
                                if (key is String && value is Boolean) editor.putBoolean(key, value)
                            }
                            editor.commit()
                        }.getOrDefault(false)
                        if (saved) runCatching { updateWidgets(appContext) }
                        result.success(saved)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
