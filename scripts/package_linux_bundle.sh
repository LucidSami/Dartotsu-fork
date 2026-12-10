#!/usr/bin/env bash
set -euo pipefail

if [ $# -lt 1 ] || [ ! -d "$1" ]; then
  echo "Usage: $0 <bundle-dir>" >&2
  exit 1
fi

BUNDLE_DIR="$(cd "$1" && pwd)"
LIB_DIR="$BUNDLE_DIR/lib"

if [ ! -x "$BUNDLE_DIR/weebverse" ] || [ ! -d "$LIB_DIR" ]; then
  echo "Invalid Flutter Linux bundle directory: $BUNDLE_DIR" >&2
  exit 1
fi

if ! command -v patchelf >/dev/null 2>&1; then
  echo "patchelf is required to patch RUNPATH in Linux bundle" >&2
  exit 1
fi

# Bundle WPE WebKit helper processes (WPENetworkProcess, WPEWebProcess,
# WPEGPUProcess) and injected-bundle plugins when present on the build host.
if [ -d "/usr/lib/wpe-webkit-2.0" ]; then
  rm -rf "$LIB_DIR/wpe-webkit-2.0"
  mkdir -p "$LIB_DIR/wpe-webkit-2.0"
  cp -aL /usr/lib/wpe-webkit-2.0/. "$LIB_DIR/wpe-webkit-2.0/"
fi

is_excluded_lib() {
  case "$1" in
    linux-vdso.so.*|\
    ld-linux-*.so.*|\
    libc.so.*|\
    libm.so.*|\
    libmvec.so.*|\
    libdl.so.*|\
    librt.so.*|\
    libpthread.so.*|\
    libresolv.so.*|\
    libutil.so.*|\
    libanl.so.*|\
    libnsl.so.*|\
    libnss_*.so.*|\
    libgcc_s.so.*|\
    libstdc++.so.*|\
    libGL.so.*|\
    libGLX.so.*|\
    libGLdispatch.so.*|\
    libEGL.so.*|\
    libOpenGL.so.*|\
    libGLESv2.so.*|\
    libvulkan.so.*|\
    libdrm.so.*|\
    libdrm_*.so.*|\
    libgbm.so.*|\
    libwayland-client.so.*|\
    libwayland-egl.so.*|\
    libwayland-cursor.so.*|\
    libX11.so.*|\
    libX11-xcb.so.*|\
    libxcb*.so.*|\
    libXext.so.*|\
    libXrender.so.*|\
    libXi.so.*|\
    libXfixes.so.*|\
    libXdamage.so.*|\
    libXcomposite.so.*|\
    libXrandr.so.*|\
    libXcursor.so.*|\
    libXinerama.so.*|\
    libXau.so.*|\
    libXdmcp.so.*|\
    libICE.so.*|\
    libSM.so.*|\
    libasound.so.*|\
    libpulse.so.*|\
    libpulse-simple.so.*|\
    libpipewire-0.3.so.*|\
    libdbus-1.so.*|\
    libsystemd.so.*|\
    libudev.so.*|\
    libcap.so.*|\
    libuuid.so.*|\
    libmount.so.*|\
    libblkid.so.*|\
    libselinux.so.*|\
    libsecret-1.so.*|\
    libgpg-error.so.*|\
    libgcrypt.so.*|\
    libglib-2.0.so.*|\
    libgobject-2.0.so.*|\
    libgio-2.0.so.*|\
    libgmodule-2.0.so.*|\
    libgtk-3.so.*|\
    libgdk-3.so.*|\
    libatk-1.0.so.*|\
    libatk-bridge-2.0.so.*|\
    libatspi.so.*|\
    libpango-1.0.so.*|\
    libpangocairo-1.0.so.*|\
    libpangoft2-1.0.so.*|\
    libcairo.so.*|\
    libcairo-gobject.so.*|\
    libgdk_pixbuf-2.0.so.*|\
    libfontconfig.so.*|\
    libfreetype.so.*|\
    libharfbuzz.so.*|\
    libz.so.*|\
    libexpat.so.*|\
    libffi.so.*|\
    libpcre2-8.so.*|\
    libepoxy.so.*|\
    libxkbcommon.so.*|\
    libfribidi.so.*|\
    libthai.so.*|\
    libdatrie.so.*|\
    libpixman-1.so.*)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

is_elf() {
  [ -f "$1" ] && [ ! -L "$1" ] && readelf -h "$1" >/dev/null 2>&1
}

has_needed() {
  is_elf "$1" && readelf -d "$1" 2>/dev/null | grep -q '(NEEDED)'
}

collect_scan_targets() {
  echo "$BUNDLE_DIR/weebverse"
  find "$LIB_DIR" -maxdepth 1 -type f -name '*.so*' ! -name 'libapp.so'
  if [ -d "$LIB_DIR/wpe-webkit-2.0" ]; then
    while IFS= read -r candidate; do
      if is_elf "$candidate"; then
        echo "$candidate"
      fi
    done < <(find "$LIB_DIR/wpe-webkit-2.0" -type f)
  fi
}

# Create SONAME symlinks (e.g. libWPEWebKit-2.0.so.1 -> .1.11.7) before scanning
# so the closure loop does not duplicate full shared libraries under symlink names.
ldconfig -n "$LIB_DIR" || true

# Fixed-point dependency closure: repeatedly scan ELF binaries/libraries until
# no additional non-core shared libraries need to be copied into $LIB_DIR.
while :; do
  copied_any=0
  while IFS= read -r target; do
    [ -e "$target" ] || continue
    while IFS= read -r line; do
      # Match "soname => /path/to/lib (0x...)"
      raw_soname="$(awk '{print $1}' <<< "$line")"
      soname="$(basename "$raw_soname")"
      arrow="$(awk '{print $2}' <<< "$line")"
      src="$(awk '{print $3}' <<< "$line")"
      [ "$arrow" = "=>" ] || continue
      if [ "$src" = "not" ]; then
        echo "Error: $soname unresolved while scanning $target" >&2
        exit 1
      fi
      [ -f "$src" ] || continue
      if is_excluded_lib "$soname"; then
        continue
      fi
      if [ ! -e "$LIB_DIR/$soname" ]; then
        cp -L "$src" "$LIB_DIR/$soname"
        chmod u+w,a+rx "$LIB_DIR/$soname"
        copied_any=1
      fi
    done < <(LD_LIBRARY_PATH="$LIB_DIR" ldd "$target" 2>/dev/null | grep ' => ' || true)
  done < <(collect_scan_targets)

  if [ "$copied_any" -eq 0 ]; then
    break
  fi
done

# Ensure executable/shared library permissions before and after patchelf.
chmod 755 "$BUNDLE_DIR/weebverse"
find "$LIB_DIR" -maxdepth 1 -type f -name '*.so*' -exec chmod u+w,a+rx {} +
if [ -d "$LIB_DIR/wpe-webkit-2.0" ]; then
  find "$LIB_DIR/wpe-webkit-2.0" -type f -exec chmod u+w,a+rx {} +
fi

# Patch RUNPATH so the binary, bundled .so libraries, and WPE helpers resolve
# sibling bundled libraries without external LD_LIBRARY_PATH.
patchelf --set-rpath '$ORIGIN/lib' "$BUNDLE_DIR/weebverse"

while IFS= read -r so; do
  if has_needed "$so"; then
    patchelf --set-rpath '$ORIGIN' "$so"
  fi
done < <(find "$LIB_DIR" -maxdepth 1 -type f -name '*.so*' ! -name 'libapp.so')

if [ -d "$LIB_DIR/wpe-webkit-2.0" ]; then
  while IFS= read -r helper; do
    if has_needed "$helper"; then
      patchelf --set-rpath '$ORIGIN/..' "$helper"
    fi
  done < <(find "$LIB_DIR/wpe-webkit-2.0" -mindepth 1 -maxdepth 1 -type f)

  while IFS= read -r nested_helper; do
    if has_needed "$nested_helper"; then
      patchelf --set-rpath '$ORIGIN/../..' "$nested_helper"
    fi
  done < <(find "$LIB_DIR/wpe-webkit-2.0" -mindepth 2 -maxdepth 2 -type f)
fi

ldconfig -n "$LIB_DIR" || true

# Strict self-containment verification with LD_LIBRARY_PATH unset.
for req in \
  "$BUNDLE_DIR/weebverse" \
  "$LIB_DIR/libweebverse_torrent.so" \
  "$LIB_DIR/librhttp.so" \
  "$LIB_DIR/libisar.so" \
  "$LIB_DIR/libmpv.so.2" \
  "$LIB_DIR/libWPEWebKit-2.0.so.1" \
  "$LIB_DIR/libwpe-1.0.so.1" \
  "$LIB_DIR/wpe-webkit-2.0/WPENetworkProcess" \
  "$LIB_DIR/wpe-webkit-2.0/WPEWebProcess" \
  "$LIB_DIR/wpe-webkit-2.0/WPEGPUProcess"
do
  if [ ! -e "$req" ]; then
    echo "Missing required Linux bundle artifact: $req" >&2
    exit 1
  fi
done

if [ "${REQUIRE_BUNDLED_RUNTIME:-0}" = "1" ] || [ -d "$BUNDLE_DIR/data/runtime/plugins" ]; then
  for req_rt in \
    "$BUNDLE_DIR/data/runtime/plugins/aniyomiDesktop-plugin.jar" \
    "$BUNDLE_DIR/data/runtime/plugins/cloudStreamDesktop-plugin.jar" \
    "$BUNDLE_DIR/data/runtime/jre-21/bin/java"
  do
    if [ ! -e "$req_rt" ]; then
      echo "Missing required Linux built-in runtime artifact: $req_rt" >&2
      exit 1
    fi
  done
  chmod +x "$BUNDLE_DIR/data/runtime/jre-21/bin/java"
  if ! env -u LD_LIBRARY_PATH "$BUNDLE_DIR/data/runtime/jre-21/bin/java" -version >/dev/null 2>&1; then
    echo "Bundled Linux JRE 21 failed health check" >&2
    exit 1
  fi
fi

if command -v nm >/dev/null 2>&1; then
  # Capture first: `nm | grep -q` under pipefail fails with SIGPIPE on a match.
  exported_syms="$(nm -D --defined-only "$BUNDLE_DIR/weebverse" 2>/dev/null || true)"
  if ! grep -qE ' [Tt] g_subprocess_launcher_spawnv$' <<<"$exported_syms"; then
    echo "Expected $BUNDLE_DIR/weebverse to export g_subprocess_launcher_spawnv" >&2
    exit 1
  fi
fi

if [ -f "$BUNDLE_DIR/data/flutter_assets/assets/images/logo.png" ]; then
  cp -f "$BUNDLE_DIR/data/flutter_assets/assets/images/logo.png" "$BUNDLE_DIR/weebverse.png"
fi

cat > "$BUNDLE_DIR/WeebVerse.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$SELF_DIR/weebverse" "$@"
EOF
chmod 755 "$BUNDLE_DIR/WeebVerse.sh"

while IFS= read -r target; do
  missing="$(env -u LD_LIBRARY_PATH ldd "$target" 2>&1 | grep 'not found' || true)"
  if [ -n "$missing" ]; then
    echo "Unresolved libraries in $target (LD_LIBRARY_PATH unset):" >&2
    echo "$missing" >&2
    exit 1
  fi
done < <(collect_scan_targets)

wpe_ldd="$(env -u LD_LIBRARY_PATH ldd "$LIB_DIR/libWPEWebKit-2.0.so.1" 2>&1)"
for bundled_dep in libjxl libharfbuzz-icu libenchant libhyphen libicui18n libicuuc; do
  resolved_line="$(grep -E "^[[:space:]]*${bundled_dep}" <<< "$wpe_ldd" | head -n 1 || true)"
  if [ -z "$resolved_line" ] || ! grep -F -q "$LIB_DIR" <<< "$resolved_line"; then
    echo "Expected $bundled_dep in libWPEWebKit-2.0.so.1 to resolve from $LIB_DIR, got: $resolved_line" >&2
    exit 1
  fi
done

echo "Verified self-contained Linux bundle at $BUNDLE_DIR"
