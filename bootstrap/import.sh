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
    ("VERSION_NAME=26.12.12", "VERSION_NAME=1.0"),
    ("PRE_VERSION_NAME=26.11.8.34-preview", "PRE_VERSION_NAME=1.0"),
    ("VERSION_CODE=632", "VERSION_CODE=640"),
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

# Enable XHTTP + lx extra protocols (TrustTunnel/MASQUE/OpenVPN/OpenConnect/IKEv2)
patch("libcore/build.sh", [
    ("-tags='with_conntrack,with_quic,with_wireguard,with_utls,with_clash_api'",
     "-tags='with_conntrack,with_quic,with_wireguard,with_utls,with_clash_api,with_xhttp,with_trusttunnel,with_openvpn,with_openconnect,with_ikev2'"),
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
# --- lx extra protocols: TrustTunnel/MASQUE/OpenVPN/OpenConnect/IKEv2 ---
# Kernel registration whitelist (libcore/box_include.go)
patch("libcore/box_include.go", [
    ('"github.com/sagernet/sing-box/protocol/http"',
     '"github.com/sagernet/sing-box/protocol/http"\n\t"github.com/sagernet/sing-box/protocol/ikev2"\n\t"github.com/sagernet/sing-box/protocol/masque"\n\t"github.com/sagernet/sing-box/protocol/openconnect"\n\t"github.com/sagernet/sing-box/protocol/openvpn"\n\t"github.com/sagernet/sing-box/protocol/trusttunnel"'),
    ("\tjuicity.RegisterOutbound(registry)",
     "\tjuicity.RegisterOutbound(registry)\n\ttrusttunnel.RegisterOutbound(registry)\n\tmasque.RegisterOutbound(registry)"),
    ("\twireguard.RegisterEndpoint(registry)",
     "\twireguard.RegisterEndpoint(registry)\n\topenvpn.RegisterEndpoint(registry)\n\topenconnect.RegisterEndpoint(registry)\n\tikev2.RegisterEndpoint(registry)"),
])

# ProxyEntity: one LxBean column, five types
PE = "app/src/main/java/io/nekohasekai/sagernet/database/ProxyEntity.kt"
patch(PE, [
    ("import io.nekohasekai.sagernet.fmt.snell.SnellBean",
     "import io.nekohasekai.sagernet.fmt.lx.LxBean\nimport io.nekohasekai.sagernet.fmt.lx.toUri\nimport io.nekohasekai.sagernet.fmt.snell.SnellBean"),
    ('@ColumnInfo(defaultValue = "NULL") var balancerBean: BalancerBean? = null,',
     '@ColumnInfo(defaultValue = "NULL") var balancerBean: BalancerBean? = null,\n    @ColumnInfo(defaultValue = "NULL") var lxBean: LxBean? = null,'),
    ("const val TYPE_BALANCER = 25",
     "const val TYPE_BALANCER = 25\n        const val TYPE_TRUSTTUNNEL = 26\n        const val TYPE_MASQUE = 27\n        const val TYPE_OPENVPN = 28\n        const val TYPE_OPENCONNECT = 29\n        const val TYPE_IKEV2 = 30"),
    ("TYPE_BALANCER -> balancerBean = KryoConverters.balancerDeserialize(byteArray)",
     "TYPE_BALANCER -> balancerBean = KryoConverters.balancerDeserialize(byteArray)\n            TYPE_TRUSTTUNNEL, TYPE_MASQUE, TYPE_OPENVPN, TYPE_OPENCONNECT, TYPE_IKEV2 -> lxBean = KryoConverters.lxDeserialize(byteArray)"),
    ('TYPE_SNELL -> "Snell"',
     'TYPE_SNELL -> "Snell"\n        TYPE_TRUSTTUNNEL -> "TrustTunnel"\n        TYPE_MASQUE -> "MASQUE"\n        TYPE_OPENVPN -> "OpenVPN"\n        TYPE_OPENCONNECT -> "OpenConnect"\n        TYPE_IKEV2 -> "IKEv2"'),
    ('TYPE_SNELL -> snellBean\n            else -> error("Undefined type $type")',
     'TYPE_SNELL -> snellBean\n            TYPE_TRUSTTUNNEL, TYPE_MASQUE, TYPE_OPENVPN, TYPE_OPENCONNECT, TYPE_IKEV2 -> lxBean\n            else -> error("Undefined type $type")'),
    ("is SnellBean -> toUri()",
     "is SnellBean -> toUri()\n            is LxBean -> toUri()"),
    ("balancerBean = null",
     "balancerBean = null\n        lxBean = null\n        snellBean = null"),
    ("""            is ConfigBean -> {
                type = TYPE_CONFIG
                configBean = bean
            }""",
     """            is ConfigBean -> {
                type = TYPE_CONFIG
                configBean = bean
            }

            is LxBean -> {
                type = when (bean.protocol) {
                    "masque" -> TYPE_MASQUE
                    "openvpn" -> TYPE_OPENVPN
                    "openconnect" -> TYPE_OPENCONNECT
                    "ikev2" -> TYPE_IKEV2
                    else -> TYPE_TRUSTTUNNEL
                }
                lxBean = bean
            }"""),
    ("TYPE_SNELL -> SnellSettingsActivity::class.java",
     "TYPE_SNELL -> SnellSettingsActivity::class.java\n                TYPE_TRUSTTUNNEL -> TrustTunnelSettingsActivity::class.java\n                TYPE_MASQUE -> MasqueSettingsActivity::class.java\n                TYPE_OPENVPN -> OpenVpnSettingsActivity::class.java\n                TYPE_OPENCONNECT -> OpenConnectSettingsActivity::class.java\n                TYPE_IKEV2 -> Ikev2SettingsActivity::class.java"),
])

# KryoConverters
patch("app/src/main/java/io/nekohasekai/sagernet/fmt/KryoConverters.java", [
    ("import io.nekohasekai.sagernet.fmt.snell.SnellBean;",
     "import io.nekohasekai.sagernet.fmt.lx.LxBean;\nimport io.nekohasekai.sagernet.fmt.snell.SnellBean;"),
    ("""    @TypeConverter
    public static SnellBean snellDeserialize(byte[] bytes) {""",
     """    @TypeConverter
    public static LxBean lxDeserialize(byte[] bytes) {
        if (JavaUtil.isEmpty(bytes)) return null;
        return deserialize(new LxBean(), bytes);
    }

    @TypeConverter
    public static SnellBean snellDeserialize(byte[] bytes) {"""),
])

# Database migration 10 -> 11 (lxBean column)
patch("app/src/main/java/io/nekohasekai/sagernet/database/SagerDatabase.kt", [
    ("version = 10,", "version = 11,"),
    ("AutoMigration(from = 9, to = 10),",
     "AutoMigration(from = 9, to = 10),\n        AutoMigration(from = 10, to = 11),"),
])

# TypeMap (universal link)
patch("app/src/main/java/io/nekohasekai/sagernet/fmt/TypeMap.kt", [
    ('this["balancer"] = ProxyEntity.TYPE_BALANCER',
     'this["balancer"] = ProxyEntity.TYPE_BALANCER\n        this["trusttunnel"] = ProxyEntity.TYPE_TRUSTTUNNEL\n        this["masque"] = ProxyEntity.TYPE_MASQUE\n        this["openvpn"] = ProxyEntity.TYPE_OPENVPN\n        this["openconnect"] = ProxyEntity.TYPE_OPENCONNECT\n        this["ikev2"] = ProxyEntity.TYPE_IKEV2'),
])

# ConfigBuilder: dispatch + endpoint types
patch("app/src/main/java/io/nekohasekai/sagernet/fmt/ConfigBuilder.kt", [
    ("import io.nekohasekai.sagernet.fmt.snell.SnellBean",
     "import io.nekohasekai.sagernet.fmt.lx.LxBean\nimport io.nekohasekai.sagernet.fmt.lx.buildSingBoxOutboundLxBean\nimport io.nekohasekai.sagernet.fmt.snell.SnellBean"),
    ('private val ENDPOINT_TYPES = setOf("wireguard")',
     'private val ENDPOINT_TYPES = setOf("wireguard", "openvpn-client", "openconnect", "ikev2-client")'),
    ("is SnellBean -> buildSingBoxOutboundSnellBean(bean)",
     "is SnellBean -> buildSingBoxOutboundSnellBean(bean)\n                    is LxBean -> buildSingBoxOutboundLxBean(bean)"),
])

# Link parsing (Formats.kt)
patch("app/src/main/java/io/nekohasekai/sagernet/ktx/Formats.kt", [
    ('"awg://", "wireguard://", "sn://"',
     '"awg://", "wireguard://", "sn://", "tt://", "trusttunnel://", "masque://", "openvpn://", "openconnect://", "ikev2://"'),
    ("""        } else if (startsWith("awg://") || startsWith("wireguard://")) {""",
     """        } else if (startsWith("tt://") || startsWith("trusttunnel://") || startsWith("masque://") ||
            startsWith("openvpn://") || startsWith("openconnect://") || startsWith("ikev2://")
        ) {
            Logs.d("Try parse lx link: $this")
            runCatching {
                entities.add(io.nekohasekai.sagernet.fmt.lx.parseLxLink(this))
            }.onFailure {
                Logs.w(it)
            }
        } else if (startsWith("awg://") || startsWith("wireguard://")) {"""),
])

# Manual-add menu + handling + manifest
patch("app/src/main/res/menu/add_profile_menu.xml", [
    ("""                    <item
                        android:id="@+id/action_new_config"
                        android:title="@string/custom_config" />""",
     """                    <item
                        android:id="@+id/action_new_trusttunnel"
                        android:title="@string/action_trusttunnel" />
                    <item
                        android:id="@+id/action_new_masque"
                        android:title="@string/action_masque" />
                    <item
                        android:id="@+id/action_new_openvpn"
                        android:title="@string/action_openvpn" />
                    <item
                        android:id="@+id/action_new_openconnect"
                        android:title="@string/action_openconnect" />
                    <item
                        android:id="@+id/action_new_ikev2"
                        android:title="@string/action_ikev2" />
                    <item
                        android:id="@+id/action_new_config"
                        android:title="@string/custom_config" />"""),
])
patch("app/src/main/java/io/nekohasekai/sagernet/ui/ConfigurationFragment.kt", [
    ("import io.nekohasekai.sagernet.ui.profile.SnellSettingsActivity",
     "import io.nekohasekai.sagernet.ui.profile.Ikev2SettingsActivity\nimport io.nekohasekai.sagernet.ui.profile.MasqueSettingsActivity\nimport io.nekohasekai.sagernet.ui.profile.OpenConnectSettingsActivity\nimport io.nekohasekai.sagernet.ui.profile.OpenVpnSettingsActivity\nimport io.nekohasekai.sagernet.ui.profile.SnellSettingsActivity\nimport io.nekohasekai.sagernet.ui.profile.TrustTunnelSettingsActivity"),
    ("""            R.id.action_new_snell -> {
                startActivity(Intent(requireActivity(), SnellSettingsActivity::class.java))
            }""",
     """            R.id.action_new_snell -> {
                startActivity(Intent(requireActivity(), SnellSettingsActivity::class.java))
            }

            R.id.action_new_trusttunnel -> {
                startActivity(Intent(requireActivity(), TrustTunnelSettingsActivity::class.java))
            }

            R.id.action_new_masque -> {
                startActivity(Intent(requireActivity(), MasqueSettingsActivity::class.java))
            }

            R.id.action_new_openvpn -> {
                startActivity(Intent(requireActivity(), OpenVpnSettingsActivity::class.java))
            }

            R.id.action_new_openconnect -> {
                startActivity(Intent(requireActivity(), OpenConnectSettingsActivity::class.java))
            }

            R.id.action_new_ikev2 -> {
                startActivity(Intent(requireActivity(), Ikev2SettingsActivity::class.java))
            }"""),
])
patch("app/src/main/AndroidManifest.xml", [
    ("""        <activity
            android:name="io.nekohasekai.sagernet.ui.profile.ChainSettingsActivity"
            android:configChanges="uiMode" />""",
     """        <activity
            android:name="io.nekohasekai.sagernet.ui.profile.TrustTunnelSettingsActivity"
            android:configChanges="uiMode" />
        <activity
            android:name="io.nekohasekai.sagernet.ui.profile.MasqueSettingsActivity"
            android:configChanges="uiMode" />
        <activity
            android:name="io.nekohasekai.sagernet.ui.profile.OpenVpnSettingsActivity"
            android:configChanges="uiMode" />
        <activity
            android:name="io.nekohasekai.sagernet.ui.profile.OpenConnectSettingsActivity"
            android:configChanges="uiMode" />
        <activity
            android:name="io.nekohasekai.sagernet.ui.profile.Ikev2SettingsActivity"
            android:configChanges="uiMode" />
        <activity
            android:name="io.nekohasekai.sagernet.ui.profile.ChainSettingsActivity"
            android:configChanges="uiMode" />"""),
])
# Long-press node card: enter reorder mode and start dragging (replaces long-press menu;
# edit/share buttons still open the menu). Fall back to menu when reorder unavailable.
patch("app/src/main/java/io/nekohasekai/sagernet/ui/ConfigurationFragment.kt", [
    ("""                    val proxyEntity = entity
                    if (!select) {
                        showNodeCascadingMenu(it, proxyEntity)
                        true
                    } else {
                        false
                    }""",
     """                    val proxyEntity = entity
                    if (!select) {
                        pf?.enterReorderMode()
                        if (pf?.isReorderMode == true) {
                            it.post { itemTouchHelper.startDrag(this) }
                        } else {
                            showNodeCascadingMenu(it, proxyEntity)
                        }
                        true
                    } else {
                        false
                    }"""),
])

# VLESS encryption (enc): config generation + libcore wiring
patch("app/src/main/java/moe/matsuri/nb4a/SingBoxOptions.java", [
    ("public Boolean reality_support_x25519mlkem768;",
     "public String encryption;\n        public Boolean reality_support_x25519mlkem768;"),
])
patch("app/src/main/java/io/nekohasekai/sagernet/fmt/v2ray/V2RayFmt.kt", [
    ("reality_support_x25519mlkem768 = bean.realitySupportX25519MLKEM768",
     "reality_support_x25519mlkem768 = bean.realitySupportX25519MLKEM768\n            if (bean.vlessEncryption.isNotBlank() && bean.vlessEncryption != \"none\") {\n                encryption = bean.vlessEncryption.trim()\n            }"),
])
patch("libcore/protocol/vless/outbound.go", [
    ('"github.com/sagernet/sing-box/option"',
     '"github.com/sagernet/sing-box/option"\n\t"github.com/sagernet/sing-box/protocol/vless/encryption"'),
    ("RealitySupportX25519MLKEM768 *bool                            `json:\"reality_support_x25519mlkem768,omitempty\"`",
     "RealitySupportX25519MLKEM768 *bool                            `json:\"reality_support_x25519mlkem768,omitempty\"`\n\tEncryption                   string                           `json:\"encryption,omitempty\"`"),
    ("\tpacketAddr           bool",
     "\tpacketAddr           bool\n\tencryption           *encryption.ClientInstance"),
    ("outbound.client, err = vless.NewClient(options.UUID, options.Flow, logger)",
     "if options.Encryption != \"\" && options.Encryption != \"none\" {\n\t\toutbound.encryption, err = newEncryptionInstance(options.Encryption)\n\t\tif err != nil {\n\t\t\treturn nil, err\n\t\t}\n\t}\n\toutbound.client, err = vless.NewClient(options.UUID, options.Flow, logger)"),
    ("""	if err != nil {
		return nil, err
	}
	switch N.NetworkName(network) {""",
     """	if err != nil {
		return nil, err
	}
	conn, err = h.wrapEncryption(ctx, conn)
	if err != nil {
		return nil, err
	}
	switch N.NetworkName(network) {"""),
    ("""	if err != nil {
		common.Close(conn)
		return nil, err
	}
	if h.xudp {""",
     """	if err != nil {
		common.Close(conn)
		return nil, err
	}
	conn, err = h.wrapEncryption(ctx, conn)
	if err != nil {
		return nil, err
	}
	if h.xudp {"""),
])


PY

# Overlay: new files that upstream does not have (lx protocol entries)
rsync -a bootstrap/overlay/ ./

echo ">> Writing Neko Max README"
cat > README.md <<'EOF'
# Neko Max for Android

Neko Max is an Android proxy client based on [OwnBox](https://github.com/Own716/OwnBoxForAndroid),
with the core swapped to [sing-box-lx](https://github.com/Leadaxe/sing-box-lx)
(a thin sing-box fork adding XHTTP transport, AmneziaWG 3.x, MASQUE and more).

- Upstream base: OwnBox 26.12.12 (`1afa21c`)
- Core: sing-box-lx `v1.15.0-lx.1-rc.8` (sing-box 1.15 base), XHTTP enabled (`with_xhttp`)\n- Extra protocols: TrustTunnel, MASQUE (WARP), OpenVPN, OpenConnect, IKEv2 entries added on top of OwnBox
- Telegram channel: https://t.me/Nekoboxmax
- Versioning: Neko Max uses its own V1.x scheme (V1.0, V1.1, V1.2, ...), independent of OwnBox version numbers. versionCode starts at 640 and increments each release.
- Package name `com.nekomax.app`, independent from OwnBox (`com.ownbox.app`), so both can be installed side by side.

## License

GPL-3.0, same as OwnBox. All upstream copyright notices are retained.
Neko Max is not affiliated with the OwnBox or sing-box-lx authors.
EOF

echo ">> Import + patches done"
git status --short | head -n 50
