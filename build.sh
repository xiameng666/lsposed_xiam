#!/usr/bin/env bash
# 手工构建 LSPosed 模块,不依赖 gradle
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
SDK="${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}"
BT="$SDK/build-tools/35.0.0"
ANDROID_JAR="$SDK/platforms/android-34/android.jar"
XPOSED_JAR="$ROOT/libs/xposed-api-82.jar"

[[ -d "$BT"           ]] || { echo "build-tools 35.0.0 not found at $BT"; exit 1; }
[[ -f "$ANDROID_JAR"  ]] || { echo "android.jar not found at $ANDROID_JAR"; exit 1; }
[[ -f "$XPOSED_JAR"   ]] || { echo "xposed jar not found at $XPOSED_JAR"; exit 1; }

OUT="$ROOT/build"
rm -rf "$OUT"
mkdir -p "$OUT"/{aapt,classes,raw}

SRC_DIR="$ROOT/app/src/main"
MANIFEST="$SRC_DIR/AndroidManifest.xml"
RES_DIR="$SRC_DIR/res"
ASSETS_DIR="$SRC_DIR/assets"
JAVA_DIR="$SRC_DIR/java"

echo "[1/5] aapt2 compile resources"
"$BT/aapt2" compile --dir "$RES_DIR" -o "$OUT/aapt/res.zip"

echo "[2/5] aapt2 link → unsigned apk + R.java"
"$BT/aapt2" link \
  -I "$ANDROID_JAR" \
  --manifest "$MANIFEST" \
  -A "$ASSETS_DIR" \
  --java "$OUT/aapt" \
  -o "$OUT/raw/app-base.apk" \
  "$OUT/aapt/res.zip"

echo "[3/5] javac (java sources + R.java)"
mapfile -t JAVA_FILES < <(find "$JAVA_DIR" "$OUT/aapt" -name '*.java')
javac -source 17 -target 17 \
  -classpath "$ANDROID_JAR:$XPOSED_JAR" \
  -d "$OUT/classes" \
  "${JAVA_FILES[@]}"

echo "[4/5] d8 → classes.dex"
"$BT/d8" --release \
  --lib "$ANDROID_JAR" \
  --output "$OUT/raw" \
  $(find "$OUT/classes" -name '*.class')

echo "[5/5] zip dex into apk + zipalign + sign"
cd "$OUT/raw"
# 把 classes.dex 塞进 apk
"$BT/aapt2" link \
  -I "$ANDROID_JAR" \
  --manifest "$MANIFEST" \
  -A "$ASSETS_DIR" \
  -o "$OUT/raw/app-with-dex.apk" \
  "$OUT/aapt/res.zip"
# 用 zip(python)添加 dex
python3 - <<EOF
import zipfile, shutil, os
shutil.copy('$OUT/raw/app-with-dex.apk', '$OUT/raw/app-pre-align.apk')
with zipfile.ZipFile('$OUT/raw/app-pre-align.apk', 'a', zipfile.ZIP_STORED) as z:
    z.write('$OUT/raw/classes.dex', arcname='classes.dex')
EOF

"$BT/zipalign" -p -f 4 "$OUT/raw/app-pre-align.apk" "$OUT/raw/app-aligned.apk"

"$BT/apksigner" sign \
  --ks "$HOME/.android/debug.keystore" \
  --ks-pass pass:android \
  --ks-key-alias androiddebugkey \
  --key-pass pass:android \
  --out "$OUT/DpxMonitor.apk" \
  "$OUT/raw/app-aligned.apk"

echo "==> $OUT/DpxMonitor.apk"
ls -la "$OUT/DpxMonitor.apk"
