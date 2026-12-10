package com.weebverse.extension_bridge

import com.weebverse.extension_bridge.common.BridgeCallbacks
var customMethods: BridgeCallbacks? = null

object CommonApi {
    fun init(methods : BridgeCallbacks) {
        customMethods = methods
    }
}