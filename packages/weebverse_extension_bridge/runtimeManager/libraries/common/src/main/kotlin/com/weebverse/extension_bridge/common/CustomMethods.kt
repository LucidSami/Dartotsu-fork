package com.weebverse.extension_bridge.common

import com.weebverse.extension_bridge.CommonApi

interface ExtensionBridgeApi {
    fun initialize(customMethods: BridgeCallbacks){
        CommonApi.init(customMethods)
    }
    fun initClient(data: String)
}

interface BridgeCallbacks {
    fun getCookies(url: String): String?
    fun setCookies(url: String, cookies: List<String>)
    fun log(level: String, message: String)
}