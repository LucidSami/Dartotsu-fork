package com.weebverse.runtimehost

import android.util.Log
import java.lang.reflect.Method

object Logger {
    private var callbackInstance: Any? = null
    private var logMethod: Method? = null

    @JvmStatic
    fun setLogCallback(callback: Any, method: Method) {
        callbackInstance = callback
        logMethod = method
    }

    fun log(message: String, level: LogLevel = LogLevel.INFO) {
        when (level) {
            LogLevel.ERROR -> Log.e("WeebVerseRuntime", message)
            LogLevel.WARNING -> Log.w("WeebVerseRuntime", message)
            LogLevel.INFO -> Log.i("WeebVerseRuntime", message)
            LogLevel.DEBUG -> Log.d("WeebVerseRuntime", message)
        }
        try {
            logMethod?.invoke(callbackInstance, level.name, "WeebVerseRuntime", message)
        } catch (e: Exception) {
            Log.e("WeebVerseRuntime", "Failed to forward log: ${e.message}")
        }
    }
}

enum class LogLevel {
    ERROR, WARNING, INFO, DEBUG
}
