package com.weebverse.extension_bridge

object CommonDesktopApi {
    lateinit var rootDir: String

    fun init(rootDirectory: String) {
        rootDir = rootDirectory
    }
}