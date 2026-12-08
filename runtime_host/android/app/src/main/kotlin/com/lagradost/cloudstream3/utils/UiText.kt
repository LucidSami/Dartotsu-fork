package com.lagradost.cloudstream3.utils

import android.content.Context
import androidx.annotation.StringRes

abstract class UiText {
    abstract fun asString(context: Context): String

    fun asStringNull(context: Context?): String? =
        if (context != null) asString(context) else toString()

    class StringValue(val value: String) : UiText() {
        override fun asString(context: Context): String = value
        override fun toString(): String = value
    }

    class DynamicString(val value: String) : UiText() {
        override fun asString(context: Context): String = value
        override fun toString(): String = value
    }

    class StringResource(@StringRes val resId: Int, vararg val args: Any) : UiText() {
        override fun asString(context: Context): String {
            return try {
                if (args.isEmpty()) context.getString(resId)
                else context.getString(resId, *args)
            } catch (_: Throwable) {
                ""
            }
        }
    }
}

fun txt(value: String?): UiText = UiText.StringValue(value ?: "")

fun txt(@StringRes resId: Int, vararg args: Any): UiText = UiText.StringResource(resId, *args)
