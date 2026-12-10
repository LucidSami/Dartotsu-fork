package com.lagradost.cloudstream3.utils

import io.ktor.http.decodeURLQueryComponent
import io.ktor.http.encodeURLParameter
import java.net.URLDecoder
import java.net.URLEncoder

fun String.encodeUri(): String {
    return URLEncoder.encode(this, "UTF-8")
}

fun String.decodeUri(): String {
    return URLDecoder.decode(this, "UTF-8")
}

object StringUtils {
    fun String.decodeUrl(): String = this.decodeURLQueryComponent()

    fun String.encodeUrl(): String = this.encodeURLParameter()

    fun String.encodeUri(): String = encodeUrl()

    fun String.decodeUri(): String = decodeUrl()
}
