#ifndef FLUTTER_PLUGIN_WEEBVERSE_EXTENSION_BRIDGE_PLUGIN_H_
#define FLUTTER_PLUGIN_WEEBVERSE_EXTENSION_BRIDGE_PLUGIN_H_

#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>

#include <memory>

namespace weebverse_extension_bridge {

class WeebVerseExtensionBridgePlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrarWindows *registrar);

  WeebVerseExtensionBridgePlugin();

  virtual ~WeebVerseExtensionBridgePlugin();

  // Disallow copy and assign.
  WeebVerseExtensionBridgePlugin(const WeebVerseExtensionBridgePlugin&) = delete;
  WeebVerseExtensionBridgePlugin& operator=(const WeebVerseExtensionBridgePlugin&) = delete;

  // Called when a method is called on this plugin's channel from Dart.
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue> &method_call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
};

}  // namespace weebverse_extension_bridge

#endif  // FLUTTER_PLUGIN_WEEBVERSE_EXTENSION_BRIDGE_PLUGIN_H_
