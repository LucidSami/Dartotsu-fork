#include "include/weebverse_extension_bridge/weebverse_extension_bridge_plugin_c_api.h"

#include <flutter/plugin_registrar_windows.h>

#include "weebverse_extension_bridge_plugin.h"

void WeebverseExtensionBridgePluginCApiRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  weebverse_extension_bridge::WeebVerseExtensionBridgePlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrarWindows>(registrar));
}
