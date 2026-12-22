#!/bin/bash
# NekoPro CI build: libcore (sing-box-lx) + preview APK + signing.
# Signing: uses KEYSTORE_BASE64/KEYSTORE_PASS/ALIAS_NAME/ALIAS_PASS secrets
# when present; otherwise generates an ephemeral CI keystore (signature
# differs between builds until secrets are configured).
set -euo pipefail
exec > >(tee /tmp/nekomax-build.log) 2>&1
trap 'echo "::error::BUILD FAILED at line $LINENO"; grep -iE "error:|e: file|FAILED|undefined:|unknown field|no required module" /tmp/nekomax-build.log | tail -25 | while IFS= read -r l; do echo "::error::$l"; done' ERR


echo ">> Freeing runner disk"
df -h / | tail -1
sudo rm -rf /usr/share/dotnet /opt/ghc /usr/local/share/boost /usr/share/swift \
  /opt/hostedtoolcache/CodeQL /usr/local/lib/android/sdk/system-images \
  /usr/local/lib/android/sdk/emulator 2>/dev/null || true
for d in "${ANDROID_HOME:-/usr/local/lib/android/sdk}"/ndk/*; do
  [ -d "$d" ] || continue
  case "$d" in */25.0.8775105) ;; *) sudo rm -rf "$d" ;; esac
done
df -h / | tail -1

echo ">> Preparing sing-box-lx source"
bash buildScript/lib/core/get_source.sh

echo ">> Building libcore"
./run lib core
test -s app/libs/libcore.aar

echo ">> Building APK"
echo "sdk.dir=${ANDROID_HOME}" > local.properties
echo "ndk.dir=${ANDROID_HOME}/ndk/25.0.8775105" >> local.properties
if [ -n "${KEYSTORE_BASE64:-}" ]; then
  echo "$KEYSTORE_BASE64" | base64 -d > release.keystore
fi
if [ ! -f "release.keystore" ] || [ -z "${KEYSTORE_PASS:-}" ]; then
  echo "::warning::No signing secrets; generating ephemeral CI keystore."
  KEYSTORE_PASS="nekomax-ci-temp"
  ALIAS_NAME="nekomax"
  ALIAS_PASS="nekomax-ci-temp"
  keytool -genkeypair -v -keystore release.keystore -alias "$ALIAS_NAME" \
    -keyalg RSA -keysize 2048 -validity 3650 \
    -storepass "$KEYSTORE_PASS" -keypass "$ALIAS_PASS" \
    -dname "CN=NekoPro CI, O=NekoPro, C=CN"
fi
echo "KEYSTORE_PASS=$KEYSTORE_PASS" >> local.properties
echo "ALIAS_NAME=${ALIAS_NAME:-ownbox}" >> local.properties
echo "ALIAS_PASS=${ALIAS_PASS:-$KEYSTORE_PASS}" >> local.properties

export BUILD_PLUGIN=none
./run init action gradle
./gradlew app:assemblePreviewRelease

APK_DIR="$(dirname "$(find app/build/outputs/apk -name '*arm64-v8a*.apk' | head -n 1)")"
APKSIGNER="$(find "${ANDROID_HOME}/build-tools" -name apksigner | sort -V | tail -n 1)"
[ -z "$APKSIGNER" ] && APKSIGNER="apksigner"

mkdir -p dist
for apk in "$APK_DIR"/*-unsigned.apk; do
  [ -f "$apk" ] || continue
  signed="dist/$(basename "${apk%-unsigned.apk}-signed.apk")"
  "$APKSIGNER" sign --ks release.keystore --ks-pass pass:"$KEYSTORE_PASS" \
    --key-pass pass:"${ALIAS_PASS:-$KEYSTORE_PASS}" \
    --ks-key-alias "${ALIAS_NAME:-ownbox}" \
    --v1-signing-enabled true --v2-signing-enabled true --v3-signing-enabled true \
    --out "$signed" "$apk"
done
for apk in "$APK_DIR"/*.apk; do
  case "$apk" in *-unsigned.apk) continue;; esac
  base="$(basename "$apk")"
  cp "$apk" "dist/${base/OwnBox/NekoPro}"
done
echo ">> Verifying APK signatures"
for apk in dist/*.apk; do
  echo "-- $apk"
  "$APKSIGNER" verify --verbose --print-certs "$apk"
done
rm -f release.keystore

cd dist
sha256sum *.apk > sha256sums.txt
ls -la
cat sha256sums.txt
