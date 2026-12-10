# Bundled Runtime Host Source

This directory contains the vendored Android runtime host (`weebverse_runtime_host.apk`) and `kotatsu_ext` library source.

## Rebuilding `weebverse_runtime_host.apk`

Always build in `/tmp/rh` (tmpfs) to keep the workspace clean and avoid exhausting local disk storage:

```bash
rm -rf /tmp/rh
cp -r runtime_host /tmp/rh
cd /tmp/rh/android && ANDROID_HOME=/home/sami/Android/Sdk ./gradlew assembleRelease --no-daemon
cp /tmp/rh/android/app/build/outputs/apk/release/app-release.apk assets/runtime/weebverse_runtime_host.apk
cp /tmp/rh/android/app/build/outputs/apk/release/app-release.apk packages/weebverse_extension_bridge/assets/runtime/weebverse_runtime_host.apk
rm -rf /tmp/rh
```

Verify both asset copies have identical SHA-256 digests and do not equal the obsolete `15538693`-byte size rejected by `WeebVerseExtensionBridgePlugin.kt`.
