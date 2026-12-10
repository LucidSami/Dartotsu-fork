#!/usr/bin/env bash
set -euo pipefail

if [ $# -lt 1 ]; then
  echo "Usage: $0 <output-jre-dir>" >&2
  exit 1
fi

OUT_DIR="$1"
JAVA_HOME_BIN="${JAVA_HOME:-}"
if [ -n "$JAVA_HOME_BIN" ] && [ -x "$JAVA_HOME_BIN/bin/jlink" ]; then
  JLINK_BIN="$JAVA_HOME_BIN/bin/jlink"
elif command -v jlink >/dev/null 2>&1; then
  JLINK_BIN="$(command -v jlink)"
else
  echo "jlink executable not found; ensure JDK 21+ is installed and JAVA_HOME is set" >&2
  exit 1
fi

MODULES="java.base,java.compiler,java.datatransfer,java.desktop,java.instrument,java.logging,java.management,java.naming,java.net.http,java.prefs,java.rmi,java.scripting,java.security.jgss,java.security.sasl,java.sql,java.transaction.xa,java.xml,jdk.charsets,jdk.crypto.cryptoki,jdk.crypto.ec,jdk.httpserver,jdk.localedata,jdk.management,jdk.naming.dns,jdk.unsupported,jdk.zipfs"

rm -rf "$OUT_DIR"
mkdir -p "$(dirname "$OUT_DIR")"

"$JLINK_BIN" \
  --add-modules "$MODULES" \
  --strip-debug \
  --no-man-pages \
  --no-header-files \
  --compress=zip-6 \
  --output "$OUT_DIR"

chmod 755 "$OUT_DIR/bin/java"
"$OUT_DIR/bin/java" -version
echo "Created bundled JRE at $OUT_DIR"
