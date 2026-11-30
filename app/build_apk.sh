#!/usr/bin/env bash
# Standalone Gradle-free builder for KEY2 VoLTE Enabler (Android 15 / API 35)
# Requires: Android SDK (build-tools + platforms/android-35) and JDK 11+

set -euo pipefail

APP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$APP_DIR")"
BUILD_DIR="$APP_DIR/build"
OUT_APK="${OUT_APK:-$REPO_ROOT/KEY2-VoLTE-Enabler.apk}"

# Locate Android SDK
SDK_DIR="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
if [ -z "$SDK_DIR" ]; then
    for candidate in "$HOME/Library/Android/sdk" "$HOME/Android/Sdk" "/opt/android-sdk"; do
        if [ -d "$candidate" ]; then
            SDK_DIR="$candidate"
            break
        fi
    done
fi
if [ -z "$SDK_DIR" ] || [ ! -d "$SDK_DIR/build-tools" ]; then
    echo "[ERROR] Android SDK not found. Set ANDROID_HOME or ANDROID_SDK_ROOT." >&2
    exit 1
fi

BUILD_TOOLS_DIR="$(ls -1 "$SDK_DIR/build-tools" | sort -V | tail -n 1)"
BT="$SDK_DIR/build-tools/$BUILD_TOOLS_DIR"
AAPT2="$BT/aapt2"
D8="$BT/d8"
ZIPALIGN="$BT/zipalign"
APKSIGNER="$BT/apksigner"

ANDROID_JAR="$SDK_DIR/platforms/android-35/android.jar"
if [ ! -f "$ANDROID_JAR" ]; then
    ANDROID_JAR="$(ls -1 "$SDK_DIR"/platforms/android-*/android.jar 2>/dev/null | sort -V | tail -n 1 || true)"
fi
if [ -z "$ANDROID_JAR" ] || [ ! -f "$ANDROID_JAR" ]; then
    echo "[ERROR] android.jar not found in $SDK_DIR/platforms." >&2
    exit 1
fi

# Locate JDK
if [ -z "${JAVA_HOME:-}" ] && [ -d "/opt/homebrew/opt/openjdk@21" ]; then
    export JAVA_HOME="/opt/homebrew/opt/openjdk@21"
fi
JAVAC="${JAVA_HOME:+$JAVA_HOME/bin/}javac"
KEYTOOL="${JAVA_HOME:+$JAVA_HOME/bin/}keytool"
if [ -n "${JAVA_HOME:-}" ]; then
    export PATH="$JAVA_HOME/bin:$PATH"
fi

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR/gen" "$BUILD_DIR/classes"

echo "[1/5] Compiling resources ($BUILD_TOOLS_DIR)..."
"$AAPT2" compile --dir "$APP_DIR/res" -o "$BUILD_DIR/compiled_res.zip"
"$AAPT2" link \
    -I "$ANDROID_JAR" \
    --manifest "$APP_DIR/AndroidManifest.xml" \
    --java "$BUILD_DIR/gen" \
    -o "$BUILD_DIR/res_only.apk" \
    "$BUILD_DIR/compiled_res.zip"

echo "[2/5] Compiling Java sources..."
JAVA_SRCS=()
while IFS= read -r f; do JAVA_SRCS+=("$f"); done < <(find "$APP_DIR/src" "$BUILD_DIR/gen" -name "*.java")
"$JAVAC" --release 11 -classpath "$ANDROID_JAR" -d "$BUILD_DIR/classes" "${JAVA_SRCS[@]}"

echo "[3/5] Dexing bytecode (d8)..."
CLASS_FILES=()
while IFS= read -r f; do CLASS_FILES+=("$f"); done < <(find "$BUILD_DIR/classes" -name "*.class")
"$D8" --lib "$ANDROID_JAR" --min-api 31 --output "$BUILD_DIR" "${CLASS_FILES[@]}"

echo "[4/5] Packaging and zipaligning APK..."
cp "$BUILD_DIR/res_only.apk" "$BUILD_DIR/unaligned.apk"
(cd "$BUILD_DIR" && zip -q -j "$BUILD_DIR/unaligned.apk" classes.dex)
"$ZIPALIGN" -p -f 4 "$BUILD_DIR/unaligned.apk" "$BUILD_DIR/aligned.apk"

echo "[5/5] Signing APK..."
if [ -n "${SIGN_KEY_PK8:-}" ] && [ -n "${SIGN_CERT_PEM:-}" ]; then
    "$APKSIGNER" sign \
        --key "$SIGN_KEY_PK8" \
        --cert "$SIGN_CERT_PEM" \
        --v1-signing-enabled true \
        --v2-signing-enabled true \
        --v3-signing-enabled true \
        --out "$OUT_APK" \
        "$BUILD_DIR/aligned.apk"
else
    KS="${SIGN_KEYSTORE:-$BUILD_DIR/debug.keystore}"
    KS_ALIAS="${SIGN_ALIAS:-androiddebugkey}"
    KS_PASS="${SIGN_PASS:-android}"
    if [ ! -f "$KS" ]; then
        "$KEYTOOL" -genkeypair -v -keystore "$KS" -storepass "$KS_PASS" \
            -alias "$KS_ALIAS" -keypass "$KS_PASS" -keyalg RSA -keysize 2048 \
            -validity 10000 -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
    fi
    "$APKSIGNER" sign \
        --ks "$KS" \
        --ks-key-alias "$KS_ALIAS" \
        --ks-pass "pass:$KS_PASS" \
        --key-pass "pass:$KS_PASS" \
        --v1-signing-enabled true \
        --v2-signing-enabled true \
        --v3-signing-enabled true \
        --out "$OUT_APK" \
        "$BUILD_DIR/aligned.apk"
fi

"$APKSIGNER" verify --verbose "$OUT_APK"
ls -lh "$OUT_APK"
