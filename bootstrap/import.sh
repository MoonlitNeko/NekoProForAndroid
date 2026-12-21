#!/bin/bash
# Neko Max bootstrap import: OwnBox upstream + sing-box-lx core patches.
# Run from the LxBox repo root. Excludes .github (workflow files cannot be
# pushed with GITHUB_TOKEN) and bootstrap/ (this tooling) from the import.
set -euo pipefail

UPSTREAM_REPO="https://github.com/Own716/OwnBoxForAndroid.git"
UPSTREAM_COMMIT="1afa21cde8e52094c07fc5d0120a5f8361ced676"
LX_TAG="v1.15.0-lx.1-rc.8"

TMP="$(mktemp -d)"
echo ">> Cloning upstream OwnBox @ $UPSTREAM_COMMIT"
git clone --filter=blob:none "$UPSTREAM_REPO" "$TMP/upstream"
git -C "$TMP/upstream" checkout --detach "$UPSTREAM_COMMIT"

echo ">> Importing upstream tree (excluding .git, .github, bootstrap)"
rsync -a --delete \
  --exclude '.git' \
  --exclude '.github' \
  --exclude 'bootstrap' \
  "$TMP/upstream/" ./

echo ">> Applying Neko Max patches"
python3 - <<'PY'
import re, pathlib

def patch(path, pairs, required=True):
    p = pathlib.Path(path)
    s = p.read_text()
    for old, new in pairs:
        if old not in s:
            if required:
                raise SystemExit(f"patch target not found in {path}: {old[:80]}")
            continue
        s = s.replace(old, new)
    p.write_text(s)
    print(f"patched {path}")

# Version + core version source
patch("nb4a.properties", [
    ("VERSION_NAME=26.12.12", "VERSION_NAME=26.12.18"),
    ("PRE_VERSION_NAME=26.11.8.34-preview", "PRE_VERSION_NAME=26.12.18-preview"),
    ("VERSION_CODE=632", "VERSION_CODE=638"),
    ("SINGBOX_VERSION=v1.15.0-beta.1", "SINGBOX_VERSION=v1.15.0-lx.1-rc.8"),
])

# Core source: Leadaxe/sing-box-lx with submodules
patch("buildScript/lib/core/get_source.sh", [
    ('echo ">> Using official sing-box $SINGBOX_VERSION"',
     'echo ">> Using sing-box-lx $SINGBOX_VERSION (Leadaxe/sing-box-lx)"'),
    ('OFFICIAL_REPO="https://github.com/SagerNet/sing-box.git"',
     'OFFICIAL_REPO="https://github.com/Leadaxe/sing-box-lx.git"'),
    ('git clone --depth 1 --branch "$SINGBOX_VERSION" "$OFFICIAL_REPO" sing-box',
     'git clone --depth 1 --recurse-submodules --branch "$SINGBOX_VERSION" "$OFFICIAL_REPO" sing-box'),
    ('git checkout --detach --force "$SINGBOX_VERSION"',
     'git checkout --detach --force "$SINGBOX_VERSION"\n  git submodule update --init --recursive --depth 1'),
    ('echo ">> Verified official sing-box $SINGBOX_VERSION at $ACTUAL_COMMIT"',
     'echo ">> Verified sing-box-lx $SINGBOX_VERSION at $ACTUAL_COMMIT"'),
])

# Enable XHTTP transport from lx
patch("libcore/build.sh", [
    ("-tags='with_conntrack,with_quic,with_wireguard,with_utls,with_clash_api'",
     "-tags='with_conntrack,with_quic,with_wireguard,with_utls,with_clash_api,with_xhttp'"),
])

# lx carries forked deps as submodules; its go.mod replaces are ignored when
# libcore is the main module, so mirror them here.
patch("libcore/go.mod", [
    ("replace github.com/sagernet/sing-box => ../../sing-box",
     "replace github.com/sagernet/sing-box => ../../sing-box\n"
     "replace github.com/sagernet/wireguard-go => ../../sing-box/submodules/wireguard-go\n"
     "replace github.com/metacubex/utls => ../../sing-box/submodules/utls\n"
     "replace github.com/sagernet/sing-tun => ../../sing-box/submodules/sing-tun\n"
     "replace github.com/sagernet/sing-quic => ../../sing-box/submodules/sing-quic"),
])

# lx changed URLTestOutboundOptions.Tolerance to *option.URLTestTolerance
patch("libcore/protocol/loadbalance/outbound.go", [
    ("tolerance:                    options.Tolerance,",
     "tolerance:                    options.Tolerance.Milliseconds(),"),
])

# lx TLS fragment options are a method string, record_fragment merged into it
patch("libcore/box.go", [
    ("naiveOpt.TLS.Fragment = false", 'naiveOpt.TLS.Fragment = ""'),
    ("naiveOpt.TLS.RecordFragment = false", "naiveOpt.TLS.RecordFragmentSetLx = false"),
])

# XHTTP: OwnBox defaults no_grpc_header=true, which breaks stream-one
# behind Cloudflare/CDN (gRPC content type keys response streaming).
patch("app/src/main/java/io/nekohasekai/sagernet/fmt/v2ray/V2RayFmt.kt", [
    ("                no_grpc_header = com.google.gson.JsonPrimitive(true)\n", ""),
])

# TG update channel: OwnBox upstream channel -> Neko Max channel
for f in ["app/src/main/java/io/nekohasekai/sagernet/ui/RouteFragment.kt",
          "app/src/main/java/io/nekohasekai/sagernet/ui/MainActivity.kt",
          "app/src/main/java/io/nekohasekai/sagernet/ui/AboutFragment.kt"]:
    patch(f, [("https://t.me/OwnBoxs", "https://t.me/Nekoboxmax")])

# APK output filename prefix
patch("buildSrc/src/main/kotlin/Helpers.kt", [
    ('"OwnBox-" + requireMetadata().getProperty("PRE_VERSION_NAME")',
     '"NekoMax-" + requireMetadata().getProperty("PRE_VERSION_NAME")'),
    ('outputFileName.replace(project.name, "OwnBox-$versionName")',
     'outputFileName.replace(project.name, "NekoMax-$versionName")'),
])


# Independent package name so Neko Max coexists with OwnBox
patch("nb4a.properties", [
    ("PACKAGE_NAME=com.ownbox.app", "PACKAGE_NAME=com.nekomax.app"),
])
for f in ["app/src/main/res/xml/shortcuts.xml",
          "app/src/main/java/io/nekohasekai/sagernet/widget/OwnBoxWidgetProvider.kt",
          "app/src/main/java/io/nekohasekai/sagernet/Constants.kt"]:
    patch(f, [("com.ownbox.app", "com.nekomax.app")])

# App display name
count = 0
for f in pathlib.Path("app/src/main/res").glob("values*/strings.xml"):
    s = f.read_text()
    ns = re.sub(r'(<string name="app_name"[^>]*>)OwnBox(</string>)', r'\1Neko Max\2', s)
    if ns != s:
        f.write_text(ns)
        count += 1
        print(f"app_name -> Neko Max in {f}")
if count == 0:
    raise SystemExit("app_name OwnBox not found in strings.xml")

# Branding: drawer title + user-visible OwnBox strings -> Neko Max
patch("app/src/main/res/layout/layout_main.xml", [
    ('android:text="OwnBox"', 'android:text="Neko Max"'),
])
patch("app/src/main/java/io/nekohasekai/sagernet/fmt/PluginEntry.kt", [
    ("https://t.me/OwnBoxs", "https://t.me/Nekoboxmax"),
])
for f in ["app/src/main/java/io/nekohasekai/sagernet/ui/UiScaleSettingsActivity.kt",
          "app/src/main/java/io/nekohasekai/sagernet/utils/CrashHandler.kt",
          "app/src/main/java/io/nekohasekai/sagernet/ui/WebviewFragment.kt"]:
    patch(f, [("OwnBox", "Neko Max")])
for f in pathlib.Path("app/src/main/res").glob("values*/strings.xml"):
    t = f.read_text()
    if "OwnBox" in t:
        f.write_text(t.replace("OwnBox", "Neko Max"))
        print(f"OwnBox -> Neko Max in {f}")
PY

echo ">> Writing Neko Max README"
cat > README.md <<'EOF'
# Neko Max for Android

Neko Max is an Android proxy client based on [OwnBox](https://github.com/Own716/OwnBoxForAndroid),
with the core swapped to [sing-box-lx](https://github.com/Leadaxe/sing-box-lx)
(a thin sing-box fork adding XHTTP transport, AmneziaWG 3.x, MASQUE and more).

- Upstream base: OwnBox 26.12.12 (`1afa21c`)
- Core: sing-box-lx `v1.15.0-lx.1-rc.8` (sing-box 1.15 base), XHTTP enabled (`with_xhttp`)
- Telegram channel: https://t.me/Nekoboxmax
- Package name `com.nekomax.app`, independent from OwnBox (`com.ownbox.app`), so both can be installed side by side.

## License

GPL-3.0, same as OwnBox. All upstream copyright notices are retained.
Neko Max is not affiliated with the OwnBox or sing-box-lx authors.
EOF

echo ">> Import + patches done"
git status --short | head -n 50
