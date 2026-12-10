#ifndef FLUTTER_PLUGIN_WEEBVERSE_EXTENSION_BRIDGE_PLUGIN_H_
#define FLUTTER_PLUGIN_WEEBVERSE_EXTENSION_BRIDGE_PLUGIN_H_

#include <flutter_linux/flutter_linux.h>

G_BEGIN_DECLS

#ifdef FLUTTER_PLUGIN_IMPL
#define FLUTTER_PLUGIN_EXPORT __attribute__((visibility("default")))
#else
#define FLUTTER_PLUGIN_EXPORT
#endif

typedef struct _WeebVerseExtensionBridgePlugin WeebVerseExtensionBridgePlugin;
typedef struct {
  GObjectClass parent_class;
} WeebVerseExtensionBridgePluginClass;

FLUTTER_PLUGIN_EXPORT GType weebverse_extension_bridge_plugin_get_type();

FLUTTER_PLUGIN_EXPORT void weebverse_extension_bridge_plugin_register_with_registrar(
    FlPluginRegistrar* registrar);

G_END_DECLS

#endif  // FLUTTER_PLUGIN_WEEBVERSE_EXTENSION_BRIDGE_PLUGIN_H_
