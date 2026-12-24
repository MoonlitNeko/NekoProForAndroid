#!/bin/bash
# NekoPro bootstrap import: OwnBox upstream + sing-box-lx core patches.
# Run from the LxBox repo root. Excludes .github (workflow files cannot be
# pushed with GITHUB_TOKEN) and bootstrap/ (this tooling) from the import.
set -euo pipefail

UPSTREAM_REPO="https://github.com/Own716/OwnBoxForAndroid.git"
UPSTREAM_COMMIT="1afa21cde8e52094c07fc5d0120a5f8361ced676"
LX_TAG="v1.15.0-lx.1-rc.9"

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

echo ">> Applying NekoPro patches"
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
    ("VERSION_NAME=26.12.12", "VERSION_NAME=1.1.0.26"),
    ("PRE_VERSION_NAME=26.11.8.34-preview", "PRE_VERSION_NAME=1.1.0.26"),
    ("VERSION_CODE=632", "VERSION_CODE=666"),
    ("LATEST_RELEASE_VERSION=26.12.12", "LATEST_RELEASE_VERSION=1.1.0.26"),
    ("SINGBOX_VERSION=v1.15.0-beta.1", "SINGBOX_VERSION=v1.15.0-lx.1-rc.9"),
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
     "-tags='with_conntrack,with_quic,with_wireguard,with_utls,with_clash_api,with_gvisor,with_xhttp,with_trusttunnel,with_openvpn,with_openconnect,with_ikev2'"),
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

# TG update channel: OwnBox upstream channel -> NekoPro channel
for f in ["app/src/main/java/io/nekohasekai/sagernet/ui/RouteFragment.kt",
          "app/src/main/java/io/nekohasekai/sagernet/ui/MainActivity.kt",
          "app/src/main/java/io/nekohasekai/sagernet/ui/AboutFragment.kt"]:
    patch(f, [("https://t.me/OwnBoxs", "https://t.me/Nekoboxmax")])

# APK output filename prefix
patch("buildSrc/src/main/kotlin/Helpers.kt", [
    ('"OwnBox-" + requireMetadata().getProperty("PRE_VERSION_NAME")',
     '"NekoPro-" + requireMetadata().getProperty("PRE_VERSION_NAME")'),
    ('outputFileName.replace(project.name, "OwnBox-$versionName")',
     'outputFileName.replace(project.name, "NekoPro-$versionName")'),
])


# Independent package name so NekoPro coexists with OwnBox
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
    ns = re.sub(r'(<string name="app_name"[^>]*>)OwnBox(</string>)', r'\1🎅 NekoPro ❄️\2', s)
    if ns != s:
        f.write_text(ns)
        count += 1
        print(f"app_name -> NekoPro in {f}")
if count == 0:
    raise SystemExit("app_name OwnBox not found in strings.xml")

# Branding: drawer title + user-visible OwnBox strings -> NekoPro
patch("app/src/main/res/layout/layout_main.xml", [
    ('android:text="OwnBox"', 'android:text="🎅 NekoPro ❄️ 🎄"'),
])
patch("app/src/main/java/io/nekohasekai/sagernet/fmt/PluginEntry.kt", [
    ("https://t.me/OwnBoxs", "https://t.me/Nekoboxmax"),
])
for f in ["app/src/main/java/io/nekohasekai/sagernet/ui/UiScaleSettingsActivity.kt",
          "app/src/main/java/io/nekohasekai/sagernet/utils/CrashHandler.kt",
          "app/src/main/java/io/nekohasekai/sagernet/ui/WebviewFragment.kt"]:
    patch(f, [("OwnBox", "NekoPro")])
for f in pathlib.Path("app/src/main/res").glob("values*/strings.xml"):
    t = f.read_text()
    if "OwnBox" in t:
        f.write_text(t.replace("OwnBox", "NekoPro"))
        print(f"OwnBox -> NekoPro in {f}")
# 1.1.0.26 Christmas: global snowfall overlay on the main screen
patch("app/src/main/java/io/nekohasekai/sagernet/ui/MainActivity.kt", [
    ("        setContentView(binding.root)",
     "        setContentView(binding.root)\n"
     "        // 🎄 Christmas snowfall overlay (non-touchable, on top)\n"
     "        binding.root.addView(SnowfallView(this), ViewGroup.LayoutParams(\n"
     "            ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))"),
])

# 1.1.0.26: custom title (long-press drawer brand to edit, like 3rd-party TG)
patch("app/src/main/java/io/nekohasekai/sagernet/database/DataStore.kt", [
    ('    var customThemeColor by configurationStore.int("custom_theme_color") { 0x00E676 }',
     '    var customThemeColor by configurationStore.int("custom_theme_color") { 0x00E676 }\n    var customTitle by configurationStore.string("custom_title") { "" }'),
])
patch("app/src/main/java/io/nekohasekai/sagernet/ui/MainActivity.kt", [
    ("        setContentView(binding.root)",
     "        setContentView(binding.root)\n"
     "        // 自定义标题：长按侧边栏标题修改\n"
     "        run {\n"
     "            val brands = listOf(binding.drawerBrand, binding.drawerBrandBlack)\n"
     "            fun applyTitle() {\n"
     "                val t = DataStore.customTitle\n"
     "                brands.forEach { it.text = if (t.isNotBlank()) t else \"🎅 NekoPro ❄️ 🎄\" }\n"
     "            }\n"
     "            applyTitle()\n"
     "            brands.forEach { brand ->\n"
     "                brand.setOnLongClickListener {\n"
     "                    val input = android.widget.EditText(this).apply {\n"
     "                        setText(DataStore.customTitle)\n"
     "                        hint = \"🎅 NekoPro ❄️ 🎄\"\n"
     "                    }\n"
     "                    MaterialAlertDialogBuilder(this)\n"
     "                        .setTitle(\"自定义标题\")\n"
     "                        .setView(input)\n"
     "                        .setPositiveButton(android.R.string.ok) { _, _ ->\n"
     "                            DataStore.customTitle = input.text.toString().trim()\n"
     "                            applyTitle()\n"
     "                        }\n"
     "                        .setNegativeButton(android.R.string.cancel, null)\n"
     "                        .show()\n"
     "                    true\n"
     "                }\n"
     "            }\n"
     "        }"),
])

# --- lx extra protocols: TrustTunnel/MASQUE/OpenVPN/OpenConnect/IKEv2 ---
# Kernel registration whitelist (libcore/box_include.go)
patch("libcore/box_include.go", [
    ('"github.com/sagernet/sing-box/protocol/http"',
     '"github.com/sagernet/sing-box/protocol/http"\n\t"github.com/sagernet/sing-box/protocol/ikev2"\n\t"github.com/sagernet/sing-box/protocol/masque"\n\t"github.com/sagernet/sing-box/protocol/openconnect"\n\t"github.com/sagernet/sing-box/protocol/openvpn"\n\t"github.com/sagernet/sing-box/protocol/trusttunnel"'),
    ("\tjuicity.RegisterOutbound(registry)",
     "\tjuicity.RegisterOutbound(registry)\n\ttrusttunnel.RegisterOutbound(registry)"),
    ("\twireguard.RegisterEndpoint(registry)",
     "\twireguard.RegisterEndpoint(registry)\n\tmasque.RegisterEndpoint(registry)\n\topenvpn.RegisterEndpoint(registry)\n\topenconnect.RegisterEndpoint(registry)\n\tikev2.RegisterEndpoint(registry)"),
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
    # Node card label: WS/other VLESS shows plain VLESS, XHTTP shows VLESS+XHTTP
    ("""        TYPE_VMESS -> if (vmessBean!!.isVLESS) {
            val vmess = vmessBean!!
            val net = vmess.type?.lowercase()
            val isXhttp = net == "xhttp" || net == "splithttp"
            val isReality = vmess.security.equals("reality", ignoreCase = true) || !vmess.realityPubKey.isNullOrBlank()
            when {
                isXhttp -> "VLESS + XHTTP"
                isReality -> "VLESS \u00b7 Reality"
                else -> "VLESS"
            }
        } else "VMess"
""",
     """        TYPE_VMESS -> if (vmessBean!!.isVLESS) {
            val net = vmessBean!!.type?.lowercase()
            if (net == "xhttp" || net == "splithttp") "VLESS+XHTTP" else "VLESS"
        } else "VMess"
"""),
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
     'private val ENDPOINT_TYPES = setOf("wireguard", "openvpn-client", "openconnect", "ikev2-client", "masque-client")'),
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
# Long-press node card: hold still and release = original node menu;
# Long-press shows the node menu immediately (original OwnBox behaviour);
# keep holding a full 2 seconds to dismiss the menu and enter drag reorder
# (drop auto-saves). Releasing before 2s leaves the menu open.
patch("app/src/main/java/io/nekohasekai/sagernet/ui/ConfigurationFragment.kt", [
    ("""                view.isLongClickable = true
                view.setOnLongClickListener {""",
     """                var lpPending = false
                var lpDragStarted = false
                var lpDownX = 0f
                var lpDownY = 0f
                var lpLastX = 0f
                var lpLastY = 0f
                var lpDownTime = 0L
                var lpMoved = false
                var lpDragRunnable: Runnable? = null
                var lpMenuShownAt = 0L
                view.setOnTouchListener { v, event ->
                    when (event.actionMasked) {
                        MotionEvent.ACTION_DOWN -> {
                            lpDownX = event.rawX
                            lpDownY = event.rawY
                            lpLastX = event.rawX
                            lpLastY = event.rawY
                            lpDownTime = System.currentTimeMillis()
                            lpMoved = false
                            lpDragRunnable?.let { v.removeCallbacks(it) }
                            lpDragRunnable = null
                            lpPending = false
                            lpDragStarted = false
                        }
                        MotionEvent.ACTION_MOVE -> {
                            if (!lpPending) {
                                lpLastX = event.rawX
                                lpLastY = event.rawY
                            }
                            if (lpPending && !lpDragStarted) {
                                val dx = event.rawX - lpDownX
                                val dy = event.rawY - lpDownY
                                // Anchor is the finger position when the long-press
                                // fired (not ACTION_DOWN): natural drift during the
                                // hold must not count as a move. The menu is already
                                // showing (long-click); holding still for a full
                                // 2 seconds dismisses it and starts drag reorder.
                                val slop = maxOf(
                                    ViewConfiguration.get(v.context).scaledTouchSlop * 3,
                                    (24 * v.resources.displayMetrics.density).toInt()
                                )
                                if (dx * dx + dy * dy > slop * slop) {
                                    lpMoved = true
                                    lpDragRunnable?.let { v.removeCallbacks(it) }
                                    lpDragRunnable = null
                                }
                            }
                        }
                        MotionEvent.ACTION_UP -> {
                            lpDragRunnable?.let { v.removeCallbacks(it) }
                            lpDragRunnable = null
                            lpPending = false
                            moe.matsuri.nb4a.ui.MenuScrimHelper.externalTouchObserver = null
                            v.parent?.requestDisallowInterceptTouchEvent(false)
                        }
                        MotionEvent.ACTION_CANCEL -> {
                            if (System.currentTimeMillis() - lpMenuShownAt > 250L) {
                                lpDragRunnable?.let { v.removeCallbacks(it) }
                                lpDragRunnable = null
                                lpPending = false
                                moe.matsuri.nb4a.ui.MenuScrimHelper.externalTouchObserver = null
                            }
                            v.parent?.requestDisallowInterceptTouchEvent(false)
                        }
                    }
                    false
                }
                view.isLongClickable = true
                view.setOnLongClickListener {"""),
    ("""                    val proxyEntity = entity
                    if (!select) {
                        showNodeCascadingMenu(it, proxyEntity)
                        true
                    } else {
                        false
                    }""",
     """                    if (!select) {
                        lpDownX = lpLastX
                        lpDownY = lpLastY
                        lpPending = true
                        lpDragStarted = false
                        it.parent?.requestDisallowInterceptTouchEvent(true)
                        val holder = this
                        val anchor = it
                        // Original OwnBox behaviour: menu pops up while still
                        // holding, not on release.
                        lpMenuShownAt = System.currentTimeMillis()
                        showNodeCascadingMenu(anchor, entity)
                        // If the popup window takes over the touch stream, the
                        // card stops receiving events; observe releases/moves
                        // through the popup touch interceptor instead.
                        moe.matsuri.nb4a.ui.MenuScrimHelper.externalTouchObserver = { ev ->
                            when (ev.actionMasked) {
                                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                                    lpDragRunnable?.let { anchor.removeCallbacks(it) }
                                    lpDragRunnable = null
                                    lpPending = false
                                    moe.matsuri.nb4a.ui.MenuScrimHelper.externalTouchObserver = null
                                }
                                MotionEvent.ACTION_MOVE -> {
                                    val dx = ev.rawX - lpDownX
                                    val dy = ev.rawY - lpDownY
                                    val slop = maxOf(
                                        ViewConfiguration.get(anchor.context).scaledTouchSlop * 3,
                                        (24 * anchor.resources.displayMetrics.density).toInt()
                                    )
                                    if (lpPending && dx * dx + dy * dy > slop * slop) {
                                        lpMoved = true
                                        lpDragRunnable?.let { anchor.removeCallbacks(it) }
                                        lpDragRunnable = null
                                    }
                                }
                            }
                        }
                        val runnable = Runnable {
                            if (lpPending && !lpDragStarted && !lpMoved) {
                                lpPending = false
                                lpDragStarted = true
                                moe.matsuri.nb4a.ui.MenuScrimHelper.externalTouchObserver = null
                                activeNodePopupMenu?.dismiss()
                                activeNodePopupMenu = null
                                moe.matsuri.nb4a.ui.MenuScrimHelper.dismissActive()
                                if (DataStore.hapticFeedback) anchor.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
                                val pf2 = parentFragment as? ConfigurationFragment
                                pf2?.enterReorderMode()
                                if (pf2?.isReorderMode == true) {
                                    itemTouchHelper.startDrag(holder)
                                }
                            }
                        }
                        lpDragRunnable = runnable
                        val delay = (2000L - (System.currentTimeMillis() - lpDownTime)).coerceAtLeast(0L)
                        anchor.postDelayed(runnable, delay)
                        true
                    } else {
                        false
                    }"""),
])

# Touch observer plumbing so a long-press menu can report finger release/move
# even when the popup window owns the touch stream.
patch("app/src/main/java/moe/matsuri/nb4a/ui/MenuScrimHelper.kt", [
    ("""    private var activeHandle: SmoothMenuPopup.Handle? = null""",
     """    private var activeHandle: SmoothMenuPopup.Handle? = null

    var externalTouchObserver: ((android.view.MotionEvent) -> Unit)? = null"""),
])
patch("app/src/main/java/io/nekohasekai/sagernet/ui/motion/SmoothMenuPopup.kt", [
    ("""        popup.setTouchInterceptor { _, event ->""",
     """        popup.setTouchInterceptor { _, event ->
            moe.matsuri.nb4a.ui.MenuScrimHelper.externalTouchObserver?.invoke(event)"""),
])

# Remove "Adjust Node Order" menu entry (long-press drag is the only entry;
# keep reset-order / sort / layout / card items)
patch("app/src/main/res/menu/add_profile_menu.xml", [
    ("""                        <item
                            android:id="@+id/action_reorder_profiles"
                            android:title="@string/action_reorder_profiles" />
""", ""),
])
patch("app/src/main/java/io/nekohasekai/sagernet/ui/ConfigurationFragment.kt", [
    ("""            R.id.action_reorder_profiles -> {
                enterReorderMode()
                return true
            }

""", ""),
    ("            val reorderItem = menu.findItem(R.id.action_reorder_profiles)\n", ""),
    ("            reorderItem?.isVisible = !isAllGroupsTab && !select\n", ""),
    ("""            reorderItem?.setOnMenuItemClickListener {
                (requireParentFragment() as? ConfigurationFragment)?.enterReorderMode()
                true
            }
""", ""),
])

# Node card actions (NekoBox style): edit / share / delete icons on the right,
# tap runs the action directly. Hidden in reorder/select/batch mode.
patch("app/src/main/res/layout/layout_profile.xml", [
    ("""                    android:contentDescription="@string/more"
                    android:focusable="true"
                    android:visibility="gone"
                    android:nextFocusLeft="@+id/container">""",
     """                    android:contentDescription="@string/share"
                    android:focusable="true"
                    android:visibility="gone"
                    android:nextFocusLeft="@+id/container">"""),
    ('app:srcCompat="@drawable/ic_baseline_more_vert_24" />\n                    </LinearLayout>',
     'app:srcCompat="@drawable/ic_social_share" />\n                    </LinearLayout>'),
])
patch("app/src/main/res/layout/layout_profile_compact.xml", [
    ("""            <androidx.appcompat.widget.AppCompatImageView
                android:id="@+id/edit"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:visibility="gone"
                app:srcCompat="@drawable/ic_image_edit" />""",
     """            <androidx.appcompat.widget.AppCompatImageView
                android:id="@+id/edit"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_gravity="center_vertical"
                android:background="?attr/selectableItemBackgroundBorderless"
                android:contentDescription="@string/edit"
                android:focusable="true"
                android:padding="8dp"
                android:visibility="gone"
                app:srcCompat="@drawable/ic_image_edit" />"""),
    ("""            <LinearLayout
                android:id="@+id/share"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:visibility="gone">

                <LinearLayout
                    android:id="@+id/share_layer"
                    android:layout_width="wrap_content"
                    android:layout_height="wrap_content">

                    <androidx.appcompat.widget.AppCompatImageView
                        android:id="@+id/shareIcon"
                        android:layout_width="wrap_content"
                        android:layout_height="wrap_content"
                        app:srcCompat="@drawable/ic_baseline_more_vert_24" />
                </LinearLayout>
            </LinearLayout>""",
     """            <LinearLayout
                android:id="@+id/share"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_gravity="center_vertical"
                android:background="?attr/selectableItemBackgroundBorderless"
                android:contentDescription="@string/share"
                android:focusable="true"
                android:visibility="gone">

                <LinearLayout
                    android:id="@+id/share_layer"
                    android:layout_width="wrap_content"
                    android:layout_height="wrap_content"
                    android:padding="8dp">

                    <androidx.appcompat.widget.AppCompatImageView
                        android:id="@+id/shareIcon"
                        android:layout_width="wrap_content"
                        android:layout_height="wrap_content"
                        app:srcCompat="@drawable/ic_social_share" />
                </LinearLayout>
            </LinearLayout>"""),
    ("""            <androidx.appcompat.widget.AppCompatImageView
                android:id="@+id/remove"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:visibility="gone"
                app:srcCompat="@drawable/ic_action_delete" />""",
     """            <androidx.appcompat.widget.AppCompatImageView
                android:id="@+id/remove"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:layout_gravity="center_vertical"
                android:background="?attr/selectableItemBackgroundBorderless"
                android:contentDescription="@string/delete"
                android:focusable="true"
                android:padding="8dp"
                android:visibility="gone"
                app:srcCompat="@drawable/ic_action_delete" />"""),
])
patch("app/src/main/java/io/nekohasekai/sagernet/ui/ConfigurationFragment.kt", [
    # share icon: share-only submenu (QR / clipboard / config)
    ("private fun showNodeCascadingMenu(anchor: View, proxyEntity: ProxyEntity) {",
     "private fun showNodeCascadingMenu(anchor: View, proxyEntity: ProxyEntity, shareOnly: Boolean = false) {"),
    ("""                popup.menuInflater.inflate(R.menu.profile_share_menu, popup.menu)""",
     """                popup.menuInflater.inflate(R.menu.profile_share_menu, popup.menu)
                if (shareOnly) {
                    popup.menu.removeGroup(R.id.group_node_ops)
                    popup.menu.removeGroup(R.id.group_node_danger)
                }"""),
    # edit icon: go straight to the edit page (same guard as menu action_edit)
    ("""                    if (DataStore.hapticFeedback) it.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
                    showNodeCascadingMenu(it, entity)
                }
                removeButton.setOnClickListener {""",
     """                    if (DataStore.hapticFeedback) it.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
                    val isSelected = pf?.isSelectedProfile(entity.id) == true
                    val isConnected = DataStore.serviceState.started && (entity.id == DataStore.currentProfile || (isSelected && pf?.isCurrentProfile(entity.id) == true))
                    if (isConnected) {
                        if (entity.type == ProxyEntity.TYPE_CHAIN) {
                            val builder = MaterialAlertDialogBuilder(requireContext())
                                .setTitle(R.string.error_title)
                                .setMessage(R.string.cannot_edit_active_profile)
                                .setPositiveButton(android.R.string.ok, null)
                                .setNeutralButton(R.string.action_view_chain) { _, _ ->
                                    openChainDetailSheet(entity, isConnected = true)
                                }
                            io.nekohasekai.sagernet.ui.motion.SmoothMotion.run { builder.showSmooth() }
                        } else {
                            alert(getString(R.string.cannot_edit_active_profile)).tryToShow()
                        }
                    } else {
                        it.context.startActivity(
                            entity.settingIntent(
                                it.context, proxyGroup.type == GroupType.SUBSCRIPTION
                            )
                        )
                    }
                }
                removeButton.setOnClickListener {"""),
    # share icon: share-only menu
    ("""                    if (!select && proxyEntity.type != ProxyEntity.TYPE_CHAIN && proxyEntity.type != ProxyEntity.TYPE_BALANCER) {
                        showNodeCascadingMenu(it, proxyEntity)
                    }""",
     """                    if (!select && proxyEntity.type != ProxyEntity.TYPE_CHAIN && proxyEntity.type != ProxyEntity.TYPE_BALANCER) {
                        showNodeCascadingMenu(it, proxyEntity, shareOnly = true)
                    }"""),
    # show the three icons (compact row bind)
    ("""                    editButton.isGone = true
                    shareLayout.isGone = true
                    removeButton.isGone = true
                    doubleColumnMenuButton.isGone = true
                    dragHandle.isVisible = adapter?.isReorderMode == true""",
     """                    val showCardActions = adapter?.isReorderMode != true && !select && !pf.isBatchMode
                    editButton.isVisible = showCardActions
                    shareLayout.isVisible = showCardActions
                    removeButton.isVisible = showCardActions
                    doubleColumnMenuButton.isGone = true
                    dragHandle.isVisible = adapter?.isReorderMode == true"""),
    # show the three icons (normal card bind)
    ("""                editButton.isGone = true
                shareLayout.isGone = true
                removeButton.isGone = true
                doubleColumnMenuButton.isGone = true
                dragHandle.isVisible = adapter?.isReorderMode == true""",
     """                val showCardActions = adapter?.isReorderMode != true && !select && !pf.isBatchMode
                editButton.isVisible = showCardActions
                shareLayout.isVisible = showCardActions
                removeButton.isVisible = showCardActions
                doubleColumnMenuButton.isGone = true
                dragHandle.isVisible = adapter?.isReorderMode == true"""),
])

# Reorder: drop = save. No toolbar check / bottom save button; leaving
# reorder mode always persists the current order (no cancel/confirm).
patch("app/src/main/res/menu/add_profile_menu.xml", [
    ("""    <item
        android:id="@+id/action_reorder_save"
        android:icon="@drawable/ic_baseline_check_24"
        android:title="@string/reorder_save"
        android:visible="false"
        app:showAsAction="always" />

""", ""),
])
patch("app/src/main/res/layout/layout_profile_list.xml", [
    ("""        <com.google.android.material.button.MaterialButton
            android:id="@+id/btn_save_reorder"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:layout_gravity="bottom|end"
            android:layout_marginEnd="16dp"
            android:layout_marginBottom="32dp"
            android:elevation="6dp"
            android:text="@string/reorder_save"
            android:textColor="?attr/colorOnPrimary"
            android:textSize="14sp"
            android:textStyle="bold"
            app:backgroundTint="?attr/colorPrimary"
            app:cornerRadius="24dp"
            app:icon="@drawable/ic_baseline_check_24"
            app:iconTint="?attr/colorOnPrimary"
            android:visibility="gone"
            tools:visibility="visible" />

""", ""),
])
patch("app/src/main/java/io/nekohasekai/sagernet/ui/ConfigurationFragment.kt", [
    # no bottom save button to show
    ("""        currentFrag.view?.findViewById<MaterialButton>(R.id.btn_save_reorder)?.let { saveBtn ->
            applySaveReorderButtonColors(saveBtn)
            saveBtn.isVisible = true
        }
""", ""),
    ("        currentFrag?.view?.findViewById<View>(R.id.btn_save_reorder)?.isGone = true\n", ""),
    ("""            view.findViewById<MaterialButton>(R.id.btn_save_reorder)?.let { saveBtn ->
                (parentFragment as? ConfigurationFragment)?.applySaveReorderButtonColors(saveBtn)
                saveBtn.setOnClickListener {
                    (parentFragment as? ConfigurationFragment)?.saveReorder()
                }
            }
""", ""),
    # no toolbar check item
    ("""        toolbar.menu.findItem(R.id.action_reorder_save)?.let {
            it.isVisible = true
            it.icon?.let { icon ->
                val tinted = icon.mutate()
                androidx.core.graphics.drawable.DrawableCompat.setTint(tinted, iconColor)
                it.icon = tinted
            }
        }
""", ""),
    ("        toolbar.menu.findItem(R.id.action_reorder_save)?.isVisible = false\n", ""),
    ("            R.id.action_reorder_save\n", ""),
    ("""            R.id.action_reorder_save -> {
                saveReorder()
                return true
            }

""", ""),
    # save silently (no toast/undo confirmation)
    ("""        ad?.saveMove()
        exitReorderMode(save = true)
""",
     """        ad?.saveMove()
        exitReorderMode(save = true)
        return
"""),
    # leaving reorder mode saves instead of cancelling
    ("""    fun cancelReorder() {
        if (!isReorderMode) return
        val currentFrag = getCurrentGroupFragment()
        currentFrag?.adapter?.cancelMove()
        exitReorderMode(save = false)
        safeSnackbar(R.string.reorder_cancelled_toast)
    }""",
     """    fun cancelReorder() {
        if (!isReorderMode) return
        saveReorder()
    }"""),
    # drop auto-saves and exits reorder mode
    ("""                    if (adapter?.isReorderMode != true) {
                        adapter?.commitMove()
                    }""",
     """                    if (adapter?.isReorderMode == true) {
                        viewHolder.itemView.post {
                            (parentFragment as? ConfigurationFragment)?.saveReorder()
                        }
                    } else {
                        adapter?.commitMove()
                    }"""),
])

# One-time flags so default-rule migration never re-adds rules the user removed
patch("app/src/main/java/io/nekohasekai/sagernet/database/DataStore.kt", [
    ('    var rulesFirstCreate by profileCacheStore.boolean("rulesFirstCreate")',
     '    var rulesFirstCreate by profileCacheStore.boolean("rulesFirstCreate")\n'
     '    var stunRuleDefaultAdded by profileCacheStore.boolean("stunRuleDefaultAdded")\n'
     '    var adsRuleDefaultEnabled by profileCacheStore.boolean("adsRuleDefaultEnabled")\n'
     '    var trackerRuleDefaultAdded by profileCacheStore.boolean("trackerRuleDefaultAdded")\n'
     '    var tencentDirectRuleDefaultAdded by profileCacheStore.boolean("tencentDirectRuleDefaultAdded")\n'
     '    var tencentDirectRuleV2 by profileCacheStore.boolean("tencentDirectRuleV2")\n'
     '    var tencentDirectRuleV3 by profileCacheStore.boolean("tencentDirectRuleV3")\n'
     '    var tencentDirectRuleV4 by profileCacheStore.boolean("tencentDirectRuleV4")\n'
     '    var tencentDirectRuleV5 by profileCacheStore.boolean("tencentDirectRuleV5")'),
])

# Default route rule: block STUN (UDP 3478/5349/19302) first, before domestic direct,
# so WebRTC cannot leak the real IP via domestic STUN servers.
patch("app/src/main/java/io/nekohasekai/sagernet/database/ProfileManager.kt", [
    # fresh installs: first default rule, enabled
    ("""            DataStore.rulesFirstCreate = true
            createRule(
                RuleEntity(
                    name = app.getString(R.string.route_opt_block_quic),""",
     """            DataStore.rulesFirstCreate = true
            DataStore.stunRuleDefaultAdded = true
            DataStore.adsRuleDefaultEnabled = true
            DataStore.trackerRuleDefaultAdded = true
            DataStore.tencentDirectRuleDefaultAdded = true
            DataStore.tencentDirectRuleV2 = true
            DataStore.tencentDirectRuleV3 = true
            DataStore.tencentDirectRuleV4 = true
            DataStore.tencentDirectRuleV5 = true
            createRule(
                RuleEntity(
                    name = "屏蔽 STUN 端口 3478/5349/19302（WebRTC 防泄露）",
                    network = "udp",
                    port = "3478\\n5349\\n19302",
                    outbound = -2,
                    enabled = true
                )
            )
            createRule(
                RuleEntity(
                    name = app.getString(R.string.route_opt_block_quic),"""),
    # existing installs: insert at front once, unless an equivalent rule exists
    ("""            if (needReload) {
                rules = SagerDatabase.rulesDao.allRules()
            }
        }
        return rules""",
     """            if (needReload) {
                rules = SagerDatabase.rulesDao.allRules()
            }
            val stunRule = rules.firstOrNull {
                it.outbound == -2L && it.network.contains("udp") &&
                    it.port.split(",", "\\n").map { p -> p.trim() }.contains("3478")
            }
            if (stunRule != null) {
                val ports = stunRule.port.split(",", "\\n")
                    .map { p -> p.trim() }.filter { p -> p.isNotEmpty() }.toMutableSet()
                val before = ports.toSet()
                ports.addAll(listOf("3478", "5349", "19302"))
                if (ports != before || stunRule.name.contains("3478（")) {
                    stunRule.port = ports.joinToString("\\n")
                    stunRule.name = "屏蔽 STUN 端口 3478/5349/19302（WebRTC 防泄露）"
                    SagerDatabase.rulesDao.updateRule(stunRule)
                    rules = SagerDatabase.rulesDao.allRules()
                }
            } else if (!DataStore.stunRuleDefaultAdded) {
                val firstOrder = rules.minOfOrNull { it.userOrder } ?: 1L
                SagerDatabase.rulesDao.createRule(
                    RuleEntity(
                        name = "屏蔽 STUN 端口 3478/5349/19302（WebRTC 防泄露）",
                        network = "udp",
                        port = "3478\\n5349\\n19302",
                        outbound = -2,
                        enabled = true,
                        userOrder = firstOrder - 1
                    )
                )
                rules = SagerDatabase.rulesDao.allRules()
            }
            DataStore.stunRuleDefaultAdded = true
        }
        return rules"""),
])

# Default route rule: block ads/trackers (geosite category-ads-all remote
# rule-set, downloaded via proxy detour; lx core skips it until cached).
patch("app/src/main/java/io/nekohasekai/sagernet/database/ProfileManager.kt", [
    ("""            createRule(
                RuleEntity(
                    name = app.getString(R.string.route_opt_block_ads),
                    ruleset = "geosite-category-ads-all",
                    outbound = -2
                )
            )""",
     """            createRule(
                RuleEntity(
                    name = app.getString(R.string.route_opt_block_ads),
                    domains = "domain:adservice.google.com\\ndomain:admob.com\\ndomain:doubleclick.net\\ndomain:pangolin-sdk-toutiao.com",
                    ruleset = "geosite-category-ads-all",
                    outbound = -2,
                    enabled = true
                )
            )"""),
    ("""            DataStore.stunRuleDefaultAdded = true
        }
        return rules""",
     """            DataStore.stunRuleDefaultAdded = true
            if (!DataStore.adsRuleDefaultEnabled) {
                val adsRule = rules.firstOrNull {
                    it.outbound == -2L && it.ruleset.contains("category-ads-all")
                }
                if (adsRule != null) {
                    if (!adsRule.enabled) {
                        adsRule.enabled = true
                        SagerDatabase.rulesDao.updateRule(adsRule)
                    }
                } else {
                    val firstOrder = rules.minOfOrNull { it.userOrder } ?: 1L
                    SagerDatabase.rulesDao.createRule(
                        RuleEntity(
                            name = app.getString(R.string.route_opt_block_ads),
                            domains = "domain:adservice.google.com\\ndomain:admob.com\\ndomain:doubleclick.net\\ndomain:pangolin-sdk-toutiao.com",
                            ruleset = "geosite-category-ads-all",
                            outbound = -2,
                            enabled = true,
                            userOrder = firstOrder - 1
                        )
                    )
                }
                DataStore.adsRuleDefaultEnabled = true
                rules = SagerDatabase.rulesDao.allRules()
            }
        }
        return rules"""),
])

# Default route rule: block common trackers by domain suffix (user's
# appcenter.ms / firebase.io / crashlytics.com plus common analytics SDKs).
# firebaseio.com (Realtime Database) is intentionally not included.
patch("app/src/main/java/io/nekohasekai/sagernet/database/ProfileManager.kt", [
    # fresh installs: after the ads rule
    ("""                    ruleset = "geosite-category-ads-all",
                    outbound = -2,
                    enabled = true
                )
            )""",
     """                    ruleset = "geosite-category-ads-all",
                    outbound = -2,
                    enabled = true
                )
            )
            createRule(
                RuleEntity(
                    name = "屏蔽跟踪器",
                    domains = "domain:appcenter.ms\\ndomain:firebase.io\\ndomain:crashlytics.com\\ndomain:google-analytics.com\\ndomain:googletagmanager.com\\ndomain:app-measurement.com\\ndomain:doubleclick.net\\ndomain:appsflyer.com\\ndomain:adjust.com\\ndomain:branch.io\\ndomain:sentry.io\\ndomain:bugsnag.com\\ndomain:mixpanel.com\\ndomain:amplitude.com\\ndomain:segment.io\\ndomain:hotjar.com\\ndomain:clarity.ms\\nfull:connect.facebook.net",
                    outbound = -2,
                    enabled = true
                )
            )"""),
    # existing installs: merge into the user's tracker rule if present, else insert
    ("""                DataStore.adsRuleDefaultEnabled = true
                rules = SagerDatabase.rulesDao.allRules()
            }
        }
        return rules""",
     """                DataStore.adsRuleDefaultEnabled = true
                rules = SagerDatabase.rulesDao.allRules()
            }
            if (!DataStore.trackerRuleDefaultAdded) {
                val trackerDomains = "domain:appcenter.ms\\ndomain:firebase.io\\ndomain:crashlytics.com\\ndomain:google-analytics.com\\ndomain:googletagmanager.com\\ndomain:app-measurement.com\\ndomain:doubleclick.net\\ndomain:appsflyer.com\\ndomain:adjust.com\\ndomain:branch.io\\ndomain:sentry.io\\ndomain:bugsnag.com\\ndomain:mixpanel.com\\ndomain:amplitude.com\\ndomain:segment.io\\ndomain:hotjar.com\\ndomain:clarity.ms\\nfull:connect.facebook.net"
                val existing = rules.firstOrNull {
                    it.outbound == -2L && it.domains.contains("appcenter.ms")
                }
                if (existing != null) {
                    val merged = (existing.domains.split("\\n") + trackerDomains.split("\\n"))
                        .map { it.trim() }.filter { it.isNotBlank() }.distinct()
                    existing.domains = merged.joinToString("\\n")
                    existing.enabled = true
                    SagerDatabase.rulesDao.updateRule(existing)
                } else {
                    val firstOrder = rules.minOfOrNull { it.userOrder } ?: 1L
                    SagerDatabase.rulesDao.createRule(
                        RuleEntity(
                            name = "屏蔽跟踪器",
                            domains = trackerDomains,
                            outbound = -2,
                            enabled = true,
                            userOrder = firstOrder - 1
                        )
                    )
                }
                DataStore.trackerRuleDefaultAdded = true
                rules = SagerDatabase.rulesDao.allRules()
            }
        }
        return rules"""),
])


# Default route rule: Tencent domains direct. Default bypass relies on
# geosite:cn / geoip:cn rule-sets only; when they miss (or are not yet
# downloaded) Tencent traffic falls through to the proxy. Explicit domain
# rule after the block rules (so STUN blocking still wins for stun.qq.com)
# and before proxy rules.
patch("app/src/main/java/io/nekohasekai/sagernet/database/ProfileManager.kt", [
    # fresh installs: right after the tracker block rule
    ("""                    name = "屏蔽跟踪器",
                    domains = "domain:appcenter.ms\\ndomain:firebase.io\\ndomain:crashlytics.com\\ndomain:google-analytics.com\\ndomain:googletagmanager.com\\ndomain:app-measurement.com\\ndomain:doubleclick.net\\ndomain:appsflyer.com\\ndomain:adjust.com\\ndomain:branch.io\\ndomain:sentry.io\\ndomain:bugsnag.com\\ndomain:mixpanel.com\\ndomain:amplitude.com\\ndomain:segment.io\\ndomain:hotjar.com\\ndomain:clarity.ms\\nfull:connect.facebook.net",
                    outbound = -2,
                    enabled = true
                )
            )""",
     """                    name = "屏蔽跟踪器",
                    domains = "domain:appcenter.ms\\ndomain:firebase.io\\ndomain:crashlytics.com\\ndomain:google-analytics.com\\ndomain:googletagmanager.com\\ndomain:app-measurement.com\\ndomain:doubleclick.net\\ndomain:appsflyer.com\\ndomain:adjust.com\\ndomain:branch.io\\ndomain:sentry.io\\ndomain:bugsnag.com\\ndomain:mixpanel.com\\ndomain:amplitude.com\\ndomain:segment.io\\ndomain:hotjar.com\\ndomain:clarity.ms\\nfull:connect.facebook.net",
                    outbound = -2,
                    enabled = true
                )
            )
            createRule(
                RuleEntity(
                    name = "腾讯直连",
                    domains = "domain:qq.com\\ndomain:tencent.com\\ndomain:wechat.com\\ndomain:weixin.com\\ndomain:qcloud.com\\ndomain:myqcloud.com\\ndomain:tencent-cloud.com\\ndomain:tencent-cloud.net\\ndomain:gtimg.com\\ndomain:qpic.cn\\ndomain:qlogo.cn\\ndomain:idqqimg.com\\ndomain:tenpay.com\\ndomain:qqmail.com\\ndomain:weiyun.com\\ndomain:myapp.com\\ndomain:smtcdns.net\\ndomain:tencentcloud.com\\ndomain:qq.cn\\ndomain:tencentvideo.com\\ndomain:qcloudcdn.com\\ndomain:tencentsuite.com\\ndomain:wechatpay.com\\ndomain:tenpay.cn\\ndomain:qqmusic.com\\ndomain:tencentmusic.com\\ndomain:kugou.com\\ndomain:kuwo.cn\\ndomain:douyu.com\\ndomain:huya.com\\ndomain:sogou.com\\ndomain:qzone.com\\ndomain:pengyou.com\\ndomain:foxmail.com\\ndomain:imqq.com\\ndomain:servicewechat.com\\ndomain:wxgateway.com\\ndomain:wxcloudrun.com\\ndomain:wxlivecdn.com\\ndomain:qlivecdn.com\\ndomain:gtimg.cn\\ndomain:acimg.cn\\ndomain:apcdns.net\\ndomain:url.cn\\ndomain:mmbizurl.cn\\ndomain:weishi.com\\ndomain:tencent.cn\\ndomain:tencent.net\\ndomain:wechatpay.cn\\ndomain:qq.com.cn\\ndomain:tencent.com.cn\\ndomain:cdntip.com\\ndomain:cdntips.com\\ndomain:cdntips.net\\ndomain:tencdns.net\\ndomain:tencentcdn.com\\ndomain:qcloudimg.com\\ndomain:qcloudcos.com\\ndomain:qcloudcos.cn\\ndomain:tencentcos.com\\ndomain:tencentcos.cn\\ndomain:apdcdn.com\\ndomain:apdcdn.net\\ndomain:smtcdns.com\\ndomain:tcdnlive.com\\ndomain:tcdnvod.com\\ndomain:tlivecdn.com\\ndomain:txlivecdn.com\\ndomain:dcloudlive.com\\ndomain:dcloudvod.com\\ndomain:cloudbase.cn\\ndomain:cloudbase.net\\ndomain:tcloudbase.com\\ndomain:my-qcloud.com\\ndomain:qcloudapps.com\\ndomain:tencentcloudapi.com\\ndomain:tencentyun.com\\ndomain:dnspod.cn\\ndomain:dnspod.com\\ndomain:wegame.com\\ndomain:wegame.com.cn\\ndomain:gtgres.com\\ndomain:gcloudsdk.com\\ndomain:gcloudcs.com\\ndomain:timibase.com\\ndomain:qqgameapp.com\\ndomain:yximg.cn\\ndomain:codm.com\\ndomain:midasbuy.com\\ndomain:gameloop.com\\ndomain:yuewen.com\\ndomain:qidian.com\\ndomain:onexmail.com\\ndomain:tapd.cn\\ndomain:tencentcs.com\\ndomain:apigwtencent.com\\ndomain:edgeone.app\\ndomain:dnsv1.com\\ngeosite:tencent",
                    outbound = -1,
                    enabled = true
                )
            )"""),
    # existing installs: merge into user's qq.com direct rule if present,
    # else insert after the block rules and renumber, once only
    ("""                DataStore.trackerRuleDefaultAdded = true
                rules = SagerDatabase.rulesDao.allRules()
            }
        }
        return rules""",
     """                DataStore.trackerRuleDefaultAdded = true
                rules = SagerDatabase.rulesDao.allRules()
            }
            if (!DataStore.tencentDirectRuleV5) {
                val tencentDomains = "domain:qq.com\\ndomain:tencent.com\\ndomain:wechat.com\\ndomain:weixin.com\\ndomain:qcloud.com\\ndomain:myqcloud.com\\ndomain:tencent-cloud.com\\ndomain:tencent-cloud.net\\ndomain:gtimg.com\\ndomain:qpic.cn\\ndomain:qlogo.cn\\ndomain:idqqimg.com\\ndomain:tenpay.com\\ndomain:qqmail.com\\ndomain:weiyun.com\\ndomain:myapp.com\\ndomain:smtcdns.net\\ndomain:tencentcloud.com\\ndomain:qq.cn\\ndomain:tencentvideo.com\\ndomain:qcloudcdn.com\\ndomain:tencentsuite.com\\ndomain:wechatpay.com\\ndomain:tenpay.cn\\ndomain:qqmusic.com\\ndomain:tencentmusic.com\\ndomain:kugou.com\\ndomain:kuwo.cn\\ndomain:douyu.com\\ndomain:huya.com\\ndomain:sogou.com\\ndomain:qzone.com\\ndomain:pengyou.com\\ndomain:foxmail.com\\ndomain:imqq.com\\ndomain:servicewechat.com\\ndomain:wxgateway.com\\ndomain:wxcloudrun.com\\ndomain:wxlivecdn.com\\ndomain:qlivecdn.com\\ndomain:gtimg.cn\\ndomain:acimg.cn\\ndomain:apcdns.net\\ndomain:url.cn\\ndomain:mmbizurl.cn\\ndomain:weishi.com\\ndomain:tencent.cn\\ndomain:tencent.net\\ndomain:wechatpay.cn\\ndomain:qq.com.cn\\ndomain:tencent.com.cn\\ndomain:cdntip.com\\ndomain:cdntips.com\\ndomain:cdntips.net\\ndomain:tencdns.net\\ndomain:tencentcdn.com\\ndomain:qcloudimg.com\\ndomain:qcloudcos.com\\ndomain:qcloudcos.cn\\ndomain:tencentcos.com\\ndomain:tencentcos.cn\\ndomain:apdcdn.com\\ndomain:apdcdn.net\\ndomain:smtcdns.com\\ndomain:tcdnlive.com\\ndomain:tcdnvod.com\\ndomain:tlivecdn.com\\ndomain:txlivecdn.com\\ndomain:dcloudlive.com\\ndomain:dcloudvod.com\\ndomain:cloudbase.cn\\ndomain:cloudbase.net\\ndomain:tcloudbase.com\\ndomain:my-qcloud.com\\ndomain:qcloudapps.com\\ndomain:tencentcloudapi.com\\ndomain:tencentyun.com\\ndomain:dnspod.cn\\ndomain:dnspod.com\\ndomain:wegame.com\\ndomain:wegame.com.cn\\ndomain:gtgres.com\\ndomain:gcloudsdk.com\\ndomain:gcloudcs.com\\ndomain:timibase.com\\ndomain:qqgameapp.com\\ndomain:yximg.cn\\ndomain:codm.com\\ndomain:midasbuy.com\\ndomain:gameloop.com\\ndomain:yuewen.com\\ndomain:qidian.com\\ndomain:onexmail.com\\ndomain:tapd.cn\\ndomain:tencentcs.com\\ndomain:apigwtencent.com\\ndomain:edgeone.app\\ndomain:dnsv1.com\\ngeosite:tencent"
                val existing = rules.firstOrNull {
                    it.outbound == -1L && (it.name == "腾讯直连" || it.domains.contains("domain:qq.com"))
                }
                if (existing != null) {
                    val merged = (existing.domains.split("\\n") + tencentDomains.split("\\n"))
                        .map { it.trim() }.filter { it.isNotBlank() }.distinct()
                    existing.domains = merged.joinToString("\\n")
                    existing.enabled = true
                    SagerDatabase.rulesDao.updateRule(existing)
                } else {
                    val tencentRule = RuleEntity(
                        name = "腾讯直连",
                        domains = tencentDomains,
                        outbound = -1,
                        enabled = true,
                        userOrder = (rules.maxOfOrNull { it.userOrder } ?: 0L) + 1
                    )
                    tencentRule.id = SagerDatabase.rulesDao.createRule(tencentRule)
                    val ordered = SagerDatabase.rulesDao.allRules().toMutableList()
                    ordered.removeAll { it.id == tencentRule.id }
                    val knownBlockIndex = ordered.indexOfLast {
                        it.outbound == -2L && (it.port.contains("3478") ||
                            it.ruleset.contains("category-ads-all") ||
                            it.domains.contains("appcenter.ms"))
                    }
                    val insertAt = if (knownBlockIndex >= 0) knownBlockIndex + 1 else 0
                    ordered.add(insertAt, tencentRule)
                    ordered.forEachIndexed { index, rule ->
                        val newOrder = (index + 1).toLong()
                        if (rule.userOrder != newOrder) {
                            rule.userOrder = newOrder
                            SagerDatabase.rulesDao.updateRule(rule)
                        }
                    }
                }
                DataStore.tencentDirectRuleDefaultAdded = true
                DataStore.tencentDirectRuleV2 = true
                DataStore.tencentDirectRuleV3 = true
                DataStore.tencentDirectRuleV4 = true
                DataStore.tencentDirectRuleV5 = true
                rules = SagerDatabase.rulesDao.allRules()
            }
        }
        return rules"""),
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


# TUN implementation adjustable: OwnBox hard-disables the preference and
# forces Sing-Tun in DataStore + config (stack=null). Unlock all four
# stacks: Sing-Tun (default, unchanged behaviour), gVisor, System, Mixed.
# gVisor/Mixed are real: libcore is built with with_gvisor (sing-tun
# submodule stack_gvisor.go / stack_mixed.go), otherwise the core would
# silently fall back to Sing-Tun for them.
patch("app/src/main/java/io/nekohasekai/sagernet/database/DataStore.kt", [
    ("""    var tunImplementation: Int
        get() = TunImplementation.SING_TUN
        set(_) {
            configurationStore.putString(Key.TUN_IMPLEMENTATION, TunImplementation.SING_TUN.toString())
        }""",
     "    var tunImplementation by configurationStore.stringToInt(Key.TUN_IMPLEMENTATION) { TunImplementation.SING_TUN }"),
])
patch("app/src/main/java/io/nekohasekai/sagernet/ui/settings/VpnSettingsFragment.kt", [
    ("""        findPreference<SimpleMenuPreference>(Key.TUN_IMPLEMENTATION)?.apply {
            summaryProvider = null
            value = io.nekohasekai.sagernet.TunImplementation.SING_TUN.toString()
            isEnabled = false
            summary = "Sing-Tun (官方最新原生协议栈)"
        }""",
     "        findPreference<SimpleMenuPreference>(Key.TUN_IMPLEMENTATION)?.onPreferenceChangeListener = reloadListener"),
])
patch("app/src/main/res/values/arrays.xml", [
    ("""    <string-array name="tun_implementation">
        <item>gVisor (兼容模式)</item>
        <item>System (兼容模式)</item>
        <item>Mixed (兼容模式)</item>
        <item>Sing-Tun (官方最新 TUN / 推荐)</item>
    </string-array>""",
     """    <string-array name="tun_implementation">
        <item>Sing-Tun (官方最新原生协议栈 / 推荐)</item>
        <item>gVisor</item>
        <item>System (系统协议栈)</item>
        <item>Mixed (混合协议栈)</item>
    </string-array>

    <string-array name="tun_implementation_values">
        <item>3</item>
        <item>0</item>
        <item>1</item>
        <item>2</item>
    </string-array>"""),
])
# Split-routing fix: with FakeDNS on, domain traffic arrives as a fake IP
# (198.18.0.0/15) and is unmapped back to the domain, so ip_cidr / geoip:cn
# route rules can never match it -- domestic CDN traffic whose hostname is
# not in geosite:cn (e.g. probe/CDN hostnames CNAME'd to Tencent/ByteDance)
# fell through to the proxy. Insert a resolve action (via dns-direct, so
# domestic CDNs resolve to domestic IPs) right before the first IP-based
# user rule, after domain rules have had their chance. Also make the
# smart-routing resolve use dns-direct instead of dns-remote (resolving via
# the proxy returns overseas CDN IPs, so geoip:cn missed there too).
patch("app/src/main/java/io/nekohasekai/sagernet/fmt/ConfigBuilder.kt", [
    ("""                    route.rules.add(Rule_DefaultOptions().apply {
                        action = "resolve"
                        server = "dns-remote"
                        strategy = genDomainStrategy(true)
                    })
                    route.rules.add(geoipRule)""",
     """                    // 1.1.0.21：resolve 只对国内/腾讯域名走 dns-direct。
                    // 无条件 dns-direct 会把国外域名（YouTube 等）用国内
                    // 解析器解析，拿到污染/假 IP（s.youtube.com ->
                    // 185.45.5.35）后打不开；国外域名不 resolve，
                    // 交代理远程解析。
                    route.rules.add(Rule_DefaultOptions().apply {
                        rule_set = mutableListOf("geosite:tencent", "geosite:cn")
                        action = "resolve"
                        server = "dns-direct"
                        strategy = genDomainStrategy(true)
                    })
                    route.rules.add(geoipRule)"""),
    ("""                    route.rules.add(Rule_DefaultOptions().apply {
                        action = "resolve"
                        server = "dns-remote"
                        strategy = genDomainStrategy(true)
                    })
                }
            }

            route.rules.addAll(0, topRouteRules)""",
     """                    // 1.1.0.21：resolve 只对国内/腾讯域名走 dns-direct。
                    // 无条件 dns-direct 会把国外域名（YouTube 等）用国内
                    // 解析器解析，拿到污染/假 IP（s.youtube.com ->
                    // 185.45.5.35）后打不开；国外域名不 resolve，
                    // 交代理远程解析。
                    route.rules.add(Rule_DefaultOptions().apply {
                        rule_set = mutableListOf("geosite:tencent", "geosite:cn")
                        action = "resolve"
                        server = "dns-direct"
                        strategy = genDomainStrategy(true)
                    })
                }
            }

            // FakeDNS 下域名流量是假 IP 还原出的域名，geoip/ip_cidr 规则
            // 永远匹配不上：主机名不在 geosite:cn 里的国内 CDN 流量会漏到
            // 代理。在第一条 IP 类用户规则前插入 resolve（走 dns-direct，
            // 国内 CDN 解析出国内 IP），让 geoip:cn 真正生效；域名规则在它
            // 之前已先行匹配，不受影响。
            if (!DataStore.globalMode) {
                // 腾讯云函数/API 网关/EdgeOne 类域名后缀直连：探针类
                // 服务常挂在 *.tencentcs.com / *.apigw.tencentcs.com 这类
                // 腾讯基础设施域名下，域名本身不在 geosite:cn 里，会被
                // 后面的代理域名规则或 final 抢走。放在用户规则最前面
                // （屏蔽类 reject 规则在 topRouteRules 里，仍优先于它，
                // STUN 屏蔽不受影响），DNS 也走 dns-direct 国内解析。
                val tencentInfraSuffixes = listOf(
                    "tencentcs.com", "apigwtencent.com", "edgeone.app", "dnsv1.com"
                )
                // 1.1.0.17：腾讯判定移入 topRouteRules、紧跟嗅探之后，
                // 排在远程 DNS 隔离/落地探针/Google Play 等一切顶层
                // 代理规则之前。上一版放在用户规则最前面仍在顶层规则
                // 之后，探针仍被顶层规则截走显示新加坡。
                val topInsertIdx = (topRouteRules.indexOfFirst {
                    (it as? Rule_DefaultOptions)?.action == "sniff"
                } + 1).coerceAtLeast(0)
                topRouteRules.add(topInsertIdx, Rule_DefaultOptions().apply {
                    domain_suffix = tencentInfraSuffixes
                    outbound = TAG_DIRECT
                })
                // 1.1.0.19：阻断应用自带 DoH/DoT 绕过。日志证实 Chrome
                // 用自带 DoH（dns.google）解析，入站目标是真实 IP 而非
                // FakeIP：resolve 动作对 IP 目标是 no-op（lx 内核
                // actionResolve 只处理域名目标），dns-direct 的国内
                // 调度永远用不上，腾讯探针域名被 Google 调度到新加坡
                // EdgeOne 边缘（43.152.x），直连拨到新加坡边缘、回显
                // 的是边缘 IP，既不是直连出口也不是代理出口，所以段
                // 内仍显示新加坡。拒绝已知 DoH 域名与 853 DoT 后，
                // Chrome 回落系统 DNS，经 hijack/FakeDNS 进入内置
                // DNS 规则（腾讯/国内走 dns-direct 国内调度），
                // resolve+地址段判定才真正生效。内核自身的
                // dns-remote/dns-direct 出站拨号不走入站规则，不受
                // 影响。插入后顺序：sniff -> DoH 阻断 -> 腾讯域名 ->
                // resolve -> 腾讯地址段（下面 insertIdx 随之顺延）。
                topRouteRules.add(topInsertIdx, Rule_DefaultOptions().apply {
                    domain_suffix = listOf(
                        "dns.google", "cloudflare-dns.com", "one.one.one.one",
                        "dns.quad9.net", "doh.opendns.com", "dns.adguard-dns.com",
                        "doh.dns.sb", "dns.nextdns.io", "doh.mullvad.net",
                        "dns.alidns.com", "doh.pub", "dns.pub",
                        "doh.360.cn", "dns.360.cn", "doh.applied-privacy.net",
                        "dns.twnic.tw", "doh.twnic.tw", "dns.rubyfish.cn"
                    )
                    action = "reject"
                })
                topRouteRules.add(topInsertIdx + 1, Rule_DefaultOptions().apply {
                    port = listOf(853)
                    action = "reject"
                })
                dns.rules.add(0, DNSRule_DefaultOptions().apply {
                    domain_suffix = tencentInfraSuffixes
                    server = "dns-direct"
                })
                dns.rules.add(0, DNSRule_DefaultOptions().apply {
                    rule_set = mutableListOf("geosite:tencent", "geosite:cn")
                    server = "dns-direct"
                })
                // 腾讯地址段（整段分配 + 原有快照合并，见下）抽成变量，
                // 前后两处直连规则共用同一份。
                val tencentPrefixes = listOf(
                        "1.12.0.0/14", "1.116.0.0/15", "1.201.184.0/22", "1.201.188.0/23",
                        "42.187.128.0/17", "42.192.0.0/15", "42.194.128.0/17", "43.128.0.0/11", "43.160.0.0/12", "43.176.0.0/14",
                        "43.180.0.0/16", "43.242.252.0/22", "43.247.196.0/22", "45.40.192.0/18",
                        "49.51.32.0/20", "49.51.48.0/22", "49.51.52.0/23", "49.51.64.0/20",
                        "49.51.80.0/21", "49.51.128.0/18", "49.51.192.0/19", "49.51.224.0/23",
                        "49.51.228.0/22", "49.51.232.0/21", "49.51.240.0/20", "49.232.0.0/14",
                        "58.87.64.0/18", "62.234.0.0/16", "81.68.0.0/14", "82.156.0.0/15",
                        "94.191.0.0/17", "101.32.0.0/18", "101.32.64.0/20", "101.32.94.0/23",
                        "101.32.96.0/19", "101.32.128.0/18", "101.32.192.0/19", "101.32.224.0/22",
                        "101.32.238.0/23", "101.32.240.0/20", "101.33.17.0/24", "101.33.32.0/21",
                        "101.33.41.0/24", "101.33.42.0/23", "101.33.44.0/22", "101.33.48.0/21",
                        "101.33.56.0/22", "101.33.64.0/18", "101.33.128.0/17", "101.34.0.0/15",
                        "101.42.0.0/15", "103.7.28.0/22", "103.38.116.0/22", "103.95.224.0/22",
                        "103.116.50.0/23", "103.205.121.0/24", "103.205.122.0/23", "103.238.16.0/22",
                        "103.242.1.0/24", "106.52.0.0/14", "109.244.0.0/16", "110.40.128.0/17",
                        "110.42.128.0/17", "111.229.0.0/16", "111.230.0.0/15", "114.117.0.0/16",
                        "114.132.0.0/16", "115.159.0.0/16", "118.24.0.0/15", "118.89.0.0/16",
                        "118.126.64.0/18", "118.195.128.0/17", "119.27.160.0/19", "119.28.0.0/17",
                        "119.28.128.0/18", "119.28.192.0/19", "119.28.224.0/20", "119.29.0.0/16",
                        "119.45.0.0/16", "119.91.0.0/16", "120.53.0.0/16", "121.4.0.0/15",
                        "121.51.0.0/16", "122.51.0.0/16", "122.152.192.0/18", "123.206.0.0/15",
                        "124.156.96.0/19", "124.156.128.0/17", "124.220.0.0/14", "128.108.0.0/16",
                        "129.28.0.0/16", "129.204.0.0/16", "129.211.0.0/16", "129.226.0.0/20",
                        "129.226.48.0/20", "129.226.64.0/18", "129.226.128.0/17", "132.232.0.0/16",
                        "134.175.0.0/16", "139.155.0.0/16", "139.186.0.0/16", "139.199.0.0/16",
                        "140.143.0.0/16", "142.86.0.0/17", "142.86.128.0/18", "142.86.192.0/21",
                        "142.86.200.0/22", "142.86.252.0/22", "146.56.192.0/18", "148.70.0.0/16",
                        "149.41.0.0/18", "149.41.128.0/17", "150.109.0.0/18", "150.109.64.0/20",
                        "150.109.80.0/21", "150.109.90.0/23", "150.109.92.0/22", "150.109.96.0/19",
                        "150.109.128.0/21", "150.109.138.0/23", "150.109.140.0/22", "150.109.144.0/20",
                        "150.109.160.0/19", "150.109.192.0/18", "150.158.0.0/16", "150.248.0.0/18",
                        "150.248.64.0/19", "150.248.96.0/20", "150.248.128.0/19", "150.248.160.0/20",
                        "150.248.192.0/19", "150.248.224.0/20", "152.136.0.0/16", "154.8.128.0/17",
                        "156.240.88.0/22", "159.75.0.0/16", "161.120.0.0/16", "162.14.0.0/16",
                        "162.62.10.0/23", "162.62.14.0/23", "162.62.42.0/23", "162.62.48.0/20",
                        "162.62.64.0/20", "162.62.80.0/21", "162.62.96.0/19", "162.62.128.0/23",
                        "162.62.132.0/22", "162.62.136.0/21", "162.62.144.0/20", "162.62.160.0/21",
                        "162.62.168.0/22", "162.62.208.0/20", "162.62.224.0/20", "162.62.240.0/21",
                        "162.62.248.0/23", "162.62.250.0/24", "162.62.253.0/24", "162.62.254.0/24",
                        "170.106.0.0/17", "170.106.128.0/18", "170.106.192.0/20", "170.106.208.0/21",
                        "172.81.192.0/18", "175.24.0.0/16", "175.27.0.0/16", "175.178.0.0/16",
                        "182.254.0.0/16", "188.131.128.0/17", "192.144.128.0/17", "193.112.0.0/16",
                        "203.156.54.0/23", "203.195.128.0/17", "203.205.128.0/23", "203.205.134.0/23",
                        "203.205.136.0/21", "203.205.144.0/22", "203.205.155.0/24", "203.205.157.0/24",
                        "203.205.188.0/24", "203.205.191.0/24", "203.205.192.0/21", "203.205.218.0/23",
                        "203.205.220.0/22", "203.205.224.0/24", "203.205.232.0/21", "203.205.248.0/21",
                        "210.73.160.0/19", "210.171.232.0/21", "210.180.74.0/23", "211.56.92.0/22",
                        "211.152.148.0/23", "211.159.128.0/17", "212.64.0.0/17", "212.129.128.0/17",
                        "2001:df5:4500::/48", "2402:4e00::/32", "240d:c000::/24"
                )
                // 腾讯 ASN 直连（真实 IP 版）：排在用户规则最前面。
                // 目标已经是真实 IP 时（浏览器 DoH 解析），先于一切用户
                // 代理域名规则判定——上一版只把 ASN 规则放在第一条 IP
                // 类规则（geoip）之前，但代理域名规则排在 geoip 前面，
                // 探针主机名先被代理规则抢走，根本走不到 ASN/geoip，
                // 目标 IP 明明在整段内仍显示海外出口。
                topRouteRules.add(topInsertIdx + 3, Rule_DefaultOptions().apply {
                    ip_cidr = tencentPrefixes
                    outbound = TAG_DIRECT
                })
                // resolve + 腾讯 ASN 的插入点：第一条 IP 类规则或第一条
                // 代理出站规则，哪个靠前用哪个。IP 直连判定必须排在
                // 任何代理判定之前，否则假 IP 流量先被代理域名规则
                // 抢走；直连域名规则在它之前仍先行匹配，不受影响。
                val insertIdx = topInsertIdx + 4
                // 腾讯 ASN 直连（resolve 后版）：腾讯 CDN 会把海外调度
                // IP 给国内解析器，geoip:cn 按国家判不出来，但目标 IP
                // 仍属腾讯网络。按整段分配覆盖 43.128.0.0/11（128-159，含此前漏掉的
                // 43.146-151 ACE 新加坡段）、43.160.0.0/12 与 IPv6 240d:c000::/24
                // 等（ACEVILLE/Tencent Cloud，含 AS139341 海外 ACE），
                // 与原有快照合并去重。副作用：这些整段基本都是腾讯云/
                // 腾讯 CDN，海外腾讯云站点也会直连、不走代理。
                // 内嵌避免远程规则集下载失败拖垮启动。
                topRouteRules.add(insertIdx + 2, Rule_DefaultOptions().apply {
                    ip_cidr = tencentPrefixes
                    outbound = TAG_DIRECT
                })
                // 1.1.0.21：resolve 改为有条件——只对国内/腾讯判定
                // 需要的域名走 dns-direct（geosite:cn/geosite:tencent
                // 与腾讯基础设施后缀），解析出真实 IP 后紧接着的腾讯
                // ASN 规则和后面的 geoip 规则才能匹配。上一版无条件
                // dns-direct 把国外域名也用国内解析器解析，YouTube
                // 等拿到污染假 IP（s.youtube.com -> 185.45.5.35 /
                // 2001::1）直接打不开；国外域名现在不 resolve，
                // 保持域名交代理远程解析。纯 IP 流量无域名，
                // resolve 自动跳过。策略跟随 IPv6 模式
                // （genDomainStrategy），解析出的 IP 只用于路由判定。
                topRouteRules.add(insertIdx, Rule_DefaultOptions().apply {
                    rule_set = mutableListOf("geosite:tencent", "geosite:cn")
                    action = "resolve"
                    server = "dns-direct"
                    strategy = genDomainStrategy(true)
                })
                topRouteRules.add(insertIdx + 1, Rule_DefaultOptions().apply {
                    domain_suffix = tencentInfraSuffixes
                    action = "resolve"
                    server = "dns-direct"
                    strategy = genDomainStrategy(true)
                })
            }

            route.rules.addAll(0, topRouteRules)"""),
])

patch("app/src/main/res/xml/settings_vpn.xml", [
    ('app:entryValues="@array/int_array_4"',
     'app:entryValues="@array/tun_implementation_values"'),
])
patch("app/src/main/java/io/nekohasekai/sagernet/fmt/ConfigBuilder.kt", [
    ("""                // sing-box 1.15 官方全面废弃 stack 字段，底层统一采用高性能原生 sing-tun 协议栈
                stack = null""",
     """                // TUN 实现可调：Sing-Tun 默认不写 stack（内核原生协议栈，
                // 与旧版行为一致）；gVisor/System/Mixed 分别写
                // stack=gvisor/system/mixed（内核带 with_gvisor 编译），
                // 切换后重启 VPN 生效。
                stack = when (DataStore.tunImplementation) {
                    io.nekohasekai.sagernet.TunImplementation.GVISOR -> "gvisor"
                    io.nekohasekai.sagernet.TunImplementation.SYSTEM -> "system"
                    io.nekohasekai.sagernet.TunImplementation.MIXED -> "mixed"
                    else -> null
                }"""),
])

# Certificate SHA-256 pinning for VLESS/VMess/Trojan: subscription links may
# carry the peer cert fingerprint (Xray pcs=, or pinSHA256=). Previously the
# client dropped it, so nodes whose SNI/cert do not validate normally needed
# allowInsecure (disable cert check). Now: import stores the pin in the
# existing certificates field, forces allowInsecure off, and config generation
# emits tls.certificate_sha256 (normalized hex/base64 -> base64) with
# insecure=false. Manually pasting a SHA-256 fingerprint into the node
# "certificates" field works the same; PEM text still goes to certificate.
patch("app/src/main/java/io/nekohasekai/sagernet/fmt/v2ray/V2RayFmt.kt", [
    ("import io.nekohasekai.sagernet.fmt.http.HttpBean",
     "import io.nekohasekai.sagernet.fmt.http.HttpBean\nimport io.nekohasekai.sagernet.fmt.hysteria.normalizeHysteriaPinSha256"),
    ("""            url.queryParameter("cert")?.let {
                certificates = it
            }""",
     """            url.queryParameter("cert")?.let {
                certificates = it
            }
            // 证书 SHA 指纹（pcs/pinSHA256 等）：填入节点后不用开
            // 禁用证书检查，导入时自动关 allowInsecure。
            (url.queryParameter("pcs") ?: url.queryParameter("pinSHA256")
                ?: url.queryParameter("pin_sha256")
                ?: url.queryParameter("certificate_sha256")
                ?: url.queryParameter("certSha256"))?.trim()
                ?.takeIf {
                    runCatching { DataStore.certSha256Pinning }.getOrDefault(true) &&
                        normalizeHysteriaPinSha256(it).isNotEmpty()
                }?.let {
                    certificates = it
                    allowInsecure = false
                }"""),
    ("""        insecure = bean.allowInsecure || runCatching { DataStore.globalAllowInsecure }.getOrDefault(false)
        val trimmedSni = bean.sni?.trim()""",
     """        // certificates 字段里是 SHA-256 指纹时走 certificate_sha256
        // pinning 并强制 insecure=false（有 pin 就不用禁用证书检查）；
        // 是 PEM 文本时仍走 certificate。
        val pinnedCertSha256 = if (!runCatching { DataStore.certSha256Pinning }.getOrDefault(true) ||
            bean.certificates.contains("BEGIN CERTIFICATE")
        ) {
            emptyList()
        } else {
            normalizeHysteriaPinSha256(bean.certificates)
        }
        // 禁用 SNI + 指纹：内核 QUIC/无 SNI 路径会先拿 IP 验证书
        // （no IP SANs）而指纹校验没接管；生成 insecure+pinning，
        // 指纹校验仍生效，只跳过域名/CA 校验。
        insecure = if (pinnedCertSha256.isNotEmpty() && bean.disableSNI == true) true
            else if (pinnedCertSha256.isNotEmpty()) false
            else bean.allowInsecure || runCatching { DataStore.globalAllowInsecure }.getOrDefault(false)
        if (pinnedCertSha256.isNotEmpty()) certificate_sha256 = pinnedCertSha256
        val trimmedSni = bean.sni?.trim()"""),
    ("""        if (bean.certificates.isNotBlank()) certificate = bean.certificates""",
     """        if (bean.certificates.isNotBlank() && pinnedCertSha256.isEmpty() &&
            normalizeHysteriaPinSha256(bean.certificates).isEmpty()
        ) {
            certificate = bean.certificates
        }"""),
    ("""                    insecure = bean.allowInsecure || runCatching { DataStore.globalAllowInsecure }.getOrDefault(false)""",
     """                    insecure = if (!certificate_sha256.isNullOrEmpty()) false
                        else bean.allowInsecure || runCatching { DataStore.globalAllowInsecure }.getOrDefault(false)"""),
])
# sing-box JSON subscription: map tls.certificate_sha256 into the node too
patch("app/src/main/java/io/nekohasekai/sagernet/fmt/SingBoxOutboundParser.kt", [
    ("import io.nekohasekai.sagernet.fmt.http.HttpBean",
     "import io.nekohasekai.sagernet.database.DataStore\nimport io.nekohasekai.sagernet.fmt.http.HttpBean"),
    ("""    allowInsecure = tls.allowInsecure
    certificates = tls.certificates
    utlsFingerprint = tls.utlsFingerprint""",
     """    allowInsecure = tls.allowInsecure
    certificates = tls.certificates
    if (certificates.isBlank() &&
        runCatching { DataStore.certSha256Pinning }.getOrDefault(true) &&
        normalizeHysteriaPinSha256(tls.certificateSha256).isNotEmpty()
    ) {
        certificates = tls.certificateSha256
        allowInsecure = false
    }
    utlsFingerprint = tls.utlsFingerprint"""),
])


# Switch for cert SHA pinning: Settings > Advanced > Security,
# "证书 SHA 指纹 Pinning" (default on). Off = do not generate/apply
# pinning: subscription fingerprints are not filled into nodes and
# tls.certificate_sha256 is not emitted.
patch("app/src/main/java/io/nekohasekai/sagernet/Constants.kt", [
    ('    const val GLOBAL_ALLOW_INSECURE = "globalAllowInsecure"',
     '    const val GLOBAL_ALLOW_INSECURE = "globalAllowInsecure"\n    const val CERT_SHA256_PINNING = "certSha256Pinning"'),
])
patch("app/src/main/java/io/nekohasekai/sagernet/database/DataStore.kt", [
    ("    var globalAllowInsecure by configurationStore.boolean(Key.GLOBAL_ALLOW_INSECURE) { false }",
     "    var globalAllowInsecure by configurationStore.boolean(Key.GLOBAL_ALLOW_INSECURE) { false }\n\n    var certSha256Pinning by configurationStore.boolean(Key.CERT_SHA256_PINNING) { true }"),
])
patch("app/src/main/res/xml/settings_advanced.xml", [
    ("""        <SwitchPreferenceCompat
            app:icon="@drawable/solar_shield_warning_linear"
            app:key="globalAllowInsecure"
            app:title="@string/global_allow_insecure" />""",
     """        <SwitchPreferenceCompat
            app:defaultValue="true"
            app:icon="@drawable/solar_shield_warning_linear"
            app:key="certSha256Pinning"
            app:summary="@string/cert_sha256_pinning_summary"
            app:title="@string/cert_sha256_pinning" />

        <SwitchPreferenceCompat
            app:icon="@drawable/solar_shield_warning_linear"
            app:key="globalAllowInsecure"
            app:title="@string/global_allow_insecure" />"""),
])
patch("app/src/main/res/values/strings.xml", [
    ('    <string name="global_allow_insecure">Always allow insecure</string>',
     '    <string name="global_allow_insecure">Always allow insecure</string>\n    <string name="cert_sha256_pinning">Certificate SHA-256 pinning</string>\n    <string name="cert_sha256_pinning_summary">Fill subscription certificate fingerprints into nodes and verify by pinning instead of disabling certificate checks. Turn off to not generate pinning.</string>'),
])
patch("app/src/main/res/values-zh-rCN/strings.xml", [
    ('    <string name="global_allow_insecure">总是跳过 TLS 证书验证</string>',
     '    <string name="global_allow_insecure">总是跳过 TLS 证书验证</string>\n    <string name="cert_sha256_pinning">证书 SHA 指纹 Pinning</string>\n    <string name="cert_sha256_pinning_summary">把订阅里的证书 SHA 指纹填入节点并按指纹验证，不用禁用证书检查。关闭则不生成指纹 pinning。</string>'),
])
patch("app/src/main/java/io/nekohasekai/sagernet/ui/settings/AdvancedSettingsFragment.kt", [
    ("        findPreference<Preference>(Key.GLOBAL_ALLOW_INSECURE)?.onPreferenceChangeListener = reloadListener",
     "        findPreference<Preference>(Key.CERT_SHA256_PINNING)?.onPreferenceChangeListener = reloadListener\n        findPreference<Preference>(Key.GLOBAL_ALLOW_INSECURE)?.onPreferenceChangeListener = reloadListener"),
])

# Update check points at NekoPro's own releases, not OwnBox upstream
# (carried from 1.1.0.20).
for _f in ["app/src/main/java/io/nekohasekai/sagernet/ui/AboutFragment.kt"] + \
        [str(x) for x in pathlib.Path("app/src/main/java/io/nekohasekai/sagernet/ui/about").glob("*.kt")]:
    _p = pathlib.Path(_f)
    if not _p.exists():
        continue
    _s = _p.read_text()
    _ns = _s.replace("Own716/OwnBoxForAndroid", "MoonlitNeko/NekoProForAndroid")
    _ns = _ns.replace("OwnBox/${BuildConfig.VERSION_NAME}", "NekoPro/${BuildConfig.VERSION_NAME}")
    if _ns != _s:
        _p.write_text(_ns)
        print(f"update-check repo -> NekoPro in {_f}")
_utils = pathlib.Path("app/src/main/java/io/nekohasekai/sagernet/ktx/Utils.kt")
if _utils.exists():
    _s = _utils.read_text()
    _ns = _s.replace('const val isPreview = BuildConfig.FLAVOR == "preview"',
                     'val isPreview = BuildConfig.VERSION_NAME.contains("preview", true)')
    if _ns != _s:
        _utils.write_text(_ns)
        print("isPreview -> version-name based")


# Manual "fetch certificate fingerprint" button (like v2rayNG): in node
# edit pages, connect to the server and fill leaf cert SHA-256.
_btn = """        <Preference
            app:icon="@drawable/ic_baseline_vpn_key_24"
            app:key="fetchCertSha256"
            app:title="获取证书指纹" />
"""
_allow_block = """        <SwitchPreferenceCompat
            app:icon="@drawable/ic_notification_enhanced_encryption"
            app:key="%s\""""
patch("app/src/main/res/xml/standard_v2ray_preferences.xml", [
    (_allow_block % "allowInsecure", _btn + (_allow_block % "allowInsecure")),
], required=False)
patch("app/src/main/res/xml/hysteria_preferences.xml", [
    (_allow_block % "serverAllowInsecure", _btn + (_allow_block % "serverAllowInsecure")),
], required=False)
patch("app/src/main/java/io/nekohasekai/sagernet/ui/profile/StandardV2RaySettingsActivity.kt", [
    ("        muxBrutal.preference.apply {",
     """        bindFetchCertSha256(
            address = { serverAddress.readStringFromCache() },
            port = { serverPort.readStringFromCache().toIntOrNull() ?: 443 },
            sni = { sni.readStringFromCache() },
            useQuic = false,
        ) { fp ->
            DataStore.profileCacheStore.putString(certificates.cacheName, fp)
            (certificates.preference as? EditTextPreference)?.text = fp
            DataStore.profileCacheStore.putBoolean(allowInsecure.cacheName, false)
            (allowInsecure.preference as? SwitchPreferenceCompat)?.isChecked = false
        }

        muxBrutal.preference.apply {"""),
])
patch("app/src/main/java/io/nekohasekai/sagernet/ui/profile/HysteriaSettingsActivity.kt", [
    ("        val authType = findPreference<SimpleMenuPreference>(Key.SERVER_AUTH_TYPE)!!",
     """        bindFetchCertSha256(
            address = { DataStore.serverAddress },
            port = { DataStore.serverPorts.substringBefore("-").substringBefore(",").trim().toIntOrNull() ?: 443 },
            sni = { DataStore.serverSNI },
            useQuic = true,
        ) { fp ->
            DataStore.serverPinSha256 = fp
            findPreference<EditTextPreference>(Key.SERVER_PIN_SHA256)?.text = fp
            DataStore.serverAllowInsecure = false
            findPreference<SwitchPreferenceCompat>(Key.SERVER_ALLOW_INSECURE)?.isChecked = false
        }

        val authType = findPreference<SimpleMenuPreference>(Key.SERVER_AUTH_TYPE)!!"""),
])


# Subscription-level certificate SHA-256 fingerprint field (like Age key):
# filled once on the subscription, applied to every imported node.
patch("app/src/main/java/io/nekohasekai/sagernet/database/SubscriptionBean.java", [
    ("    public String serverDnsResolver;", "    public String serverDnsResolver;\n    public String certSha256;"),
    ("        output.writeInt(5);", "        output.writeInt(6);"),
    ("        output.writeBoolean(retainValidNodes != null && retainValidNodes);",
     "        output.writeBoolean(retainValidNodes != null && retainValidNodes);\n\n        // v6\n        output.writeString(certSha256 == null ? \"\" : certSha256);"),
    ("""        if (version >= 5) {
            retainValidNodes = input.readBoolean();
        } else {
            retainValidNodes = false;
        }""",
     """        if (version >= 5) {
            retainValidNodes = input.readBoolean();
        } else {
            retainValidNodes = false;
        }

        if (version >= 6) {
            certSha256 = input.readString();
        } else {
            certSha256 = "";
        }"""),
    ('        if (serverDnsResolver == null) serverDnsResolver = "";',
     '        if (serverDnsResolver == null) serverDnsResolver = "";\n        if (certSha256 == null) certSha256 = "";'),
])
patch("app/src/main/java/io/nekohasekai/sagernet/Constants.kt", [
    ('    const val SUBSCRIPTION_LINK = "subscriptionLink"',
     '    const val SUBSCRIPTION_LINK = "subscriptionLink"\n    const val SUBSCRIPTION_CERT_SHA256 = "subscriptionCertSha256"'),
])
patch("app/src/main/java/io/nekohasekai/sagernet/database/DataStore.kt", [
    ("    var subscriptionLink by profileCacheStore.string(Key.SUBSCRIPTION_LINK)",
     "    var subscriptionLink by profileCacheStore.string(Key.SUBSCRIPTION_LINK)\n    var subscriptionCertSha256 by profileCacheStore.string(Key.SUBSCRIPTION_CERT_SHA256)"),
])
patch("app/src/main/res/xml/group_preferences.xml", [
    ('''        <SwitchPreferenceCompat
            app:icon="@drawable/ic_baseline_manage_search_24"
            app:key="subscriptionForceResolve"''',
     '''        <EditTextPreference
            app:icon="@drawable/ic_baseline_vpn_key_24"
            app:key="subscriptionCertSha256"
            app:title="证书指纹 (SHA-256，可选)"
            app:useSimpleSummaryProvider="true" />

        <SwitchPreferenceCompat
            app:icon="@drawable/ic_baseline_manage_search_24"
            app:key="subscriptionForceResolve"'''),
])
patch("app/src/main/java/io/nekohasekai/sagernet/ui/GroupSettingsActivity.kt", [
    ("        DataStore.subscriptionLink = subscription.link",
     "        DataStore.subscriptionLink = subscription.link\n        DataStore.subscriptionCertSha256 = subscription.certSha256 ?: \"\""),
    ("                link = DataStore.subscriptionLink",
     "                link = DataStore.subscriptionLink\n                certSha256 = DataStore.subscriptionCertSha256"),
])
patch("app/src/main/java/io/nekohasekai/sagernet/group/RawUpdater.kt", [
    ("        if (subscription.forceResolve) forceResolve(proxies, proxyGroup.id)",
     """        val subCertSha256 = subscription.certSha256?.trim().orEmpty()
        if (subCertSha256.isNotEmpty()) {
            for (proxy in proxies) {
                when (proxy) {
                    is StandardV2RayBean -> {
                        proxy.certificates = subCertSha256
                        proxy.allowInsecure = false
                    }
                    is HysteriaBean -> {
                        proxy.pinSha256 = subCertSha256
                        proxy.allowInsecure = false
                    }
                    is TuicBean -> {
                        proxy.caText = subCertSha256
                        proxy.allowInsecure = false
                    }
                    is AnyTLSBean -> {
                        proxy.certificates = subCertSha256
                        proxy.allowInsecure = false
                    }
                    is io.nekohasekai.sagernet.fmt.lx.LxBean -> {
                        if (proxy.protocol == "trusttunnel" || proxy.protocol == "masque") {
                            proxy.certSha256 = subCertSha256
                            proxy.insecure = false
                        }
                    }
                }
            }
        }

        if (subscription.forceResolve) forceResolve(proxies, proxyGroup.id)"""),
])



# 1.1.0.23: cert fingerprint field + fetch button for the remaining TLS
# protocols. TUIC/AnyTLS store the fingerprint in their existing
# certificates field (PEM text still goes to certificate, a SHA-256
# fingerprint goes to tls.certificate_sha256 with insecure=false, same as
# VLESS/VMess/Trojan). ShadowTLS already generated pinning via
# buildSingBoxOutboundTLS, only the button was missing. Juicity already
# had pinned_certchain_sha256; its fetch uses the cert-chain hash.
# Naive/Trojan-Go run through external plugin cores with no verified
# fingerprint pinning, so no fake field there.
for _xml, _key in [
    ("app/src/main/res/xml/tuic_preferences.xml", "serverAllowInsecure"),
    ("app/src/main/res/xml/anytls_preferences.xml", "allowInsecure"),
    ("app/src/main/res/xml/shadowtls_preferences.xml", "allowInsecure"),
    ("app/src/main/res/xml/juicity_preferences.xml", "serverAllowInsecure"),
]:
    patch(_xml, [(_allow_block % _key, _btn + (_allow_block % _key))], required=False)

patch("app/src/main/java/io/nekohasekai/sagernet/fmt/tuic/TuicFmt.kt", [
    ("import io.nekohasekai.sagernet.database.DataStore",
     "import io.nekohasekai.sagernet.database.DataStore\nimport io.nekohasekai.sagernet.fmt.hysteria.normalizeHysteriaPinSha256"),
    ("""        link.queryParameter("allow_insecure")?.let {
            if (it == "1") allowInsecure = true
        }""",
     """        link.queryParameter("allow_insecure")?.let {
            if (it == "1") allowInsecure = true
        }
        (link.queryParameter("pcs") ?: link.queryParameter("pinSHA256")
            ?: link.queryParameter("certificate_sha256"))?.trim()
            ?.takeIf {
                runCatching { DataStore.certSha256Pinning }.getOrDefault(true) &&
                    normalizeHysteriaPinSha256(it).isNotEmpty()
            }?.let {
                caText = it
                allowInsecure = false
            }"""),
    ("""            if (bean.caText.isNotBlank()) {
                certificate = bean.caText
            }
            disable_sni = bean.disableSNI
            insecure = bean.allowInsecure || DataStore.globalAllowInsecure""",
     """            val pinnedCertSha256 = if (!runCatching { DataStore.certSha256Pinning }.getOrDefault(true) ||
                bean.caText.contains("BEGIN CERTIFICATE")
            ) {
                emptyList()
            } else {
                normalizeHysteriaPinSha256(bean.caText)
            }
            if (pinnedCertSha256.isNotEmpty()) {
                certificate_sha256 = pinnedCertSha256
            } else if (bean.caText.isNotBlank()) {
                certificate = bean.caText
            }
            disable_sni = bean.disableSNI
            // 禁用 SNI + 指纹同时开：insecure+pinning（见 V2Ray 处说明）
            insecure = if (pinnedCertSha256.isNotEmpty() && bean.disableSNI) true
                else if (pinnedCertSha256.isNotEmpty()) false
                else bean.allowInsecure || DataStore.globalAllowInsecure"""),
])
patch("app/src/main/java/io/nekohasekai/sagernet/ui/profile/TuicSettingsActivity.kt", [
    ("""        findPreference<EditTextPreference>(Key.SERVER_PASSWORD)!!.apply {
            summaryProvider = PasswordSummaryProvider
        }""",
     """        findPreference<EditTextPreference>(Key.SERVER_PASSWORD)!!.apply {
            summaryProvider = PasswordSummaryProvider
        }

        bindFetchCertSha256(
            address = { DataStore.serverAddress },
            port = { DataStore.serverPort },
            sni = { DataStore.serverSNI },
            useQuic = true,
        ) { fp ->
            DataStore.serverCertificates = fp
            findPreference<EditTextPreference>(Key.SERVER_CERTIFICATES)?.text = fp
            DataStore.serverAllowInsecure = false
            findPreference<SwitchPreferenceCompat>(Key.SERVER_ALLOW_INSECURE)?.isChecked = false
        }"""),
])

patch("app/src/main/java/moe/matsuri/nb4a/proxy/anytls/AnyTLSFmt.kt", [
    ("import io.nekohasekai.sagernet.database.DataStore",
     "import io.nekohasekai.sagernet.database.DataStore\nimport io.nekohasekai.sagernet.fmt.hysteria.normalizeHysteriaPinSha256"),
    ("""            insecure = bean.allowInsecure || globalAllowInsecure
            alpn = bean.alpn.blankAsNull()?.listByLineOrComma()
            bean.certificates.blankAsNull()?.let {
                certificate = it
            }""",
     """            val pinnedCertSha256 = if (!runCatching { DataStore.certSha256Pinning }.getOrDefault(true) ||
                bean.certificates.contains("BEGIN CERTIFICATE")
            ) {
                emptyList()
            } else {
                normalizeHysteriaPinSha256(bean.certificates)
            }
            insecure = if (pinnedCertSha256.isNotEmpty() && bean.disableSNI == true) true
                else if (pinnedCertSha256.isNotEmpty()) false
                else bean.allowInsecure || globalAllowInsecure
            alpn = bean.alpn.blankAsNull()?.listByLineOrComma()
            if (pinnedCertSha256.isNotEmpty()) {
                certificate_sha256 = pinnedCertSha256
            } else {
                bean.certificates.blankAsNull()?.let {
                    certificate = it
                }
            }"""),
    ("""        link.queryParameter("insecure")?.also {
            allowInsecure = it == "1" || it == "true"
        }""",
     """        link.queryParameter("insecure")?.also {
            allowInsecure = it == "1" || it == "true"
        }
        (link.queryParameter("pcs") ?: link.queryParameter("pinSHA256")
            ?: link.queryParameter("certificate_sha256"))?.trim()
            ?.takeIf {
                runCatching { DataStore.certSha256Pinning }.getOrDefault(true) &&
                    normalizeHysteriaPinSha256(it).isNotEmpty()
            }?.let {
                certificates = it
                allowInsecure = false
            }"""),
])
patch("app/src/main/java/moe/matsuri/nb4a/proxy/anytls/AnyTLSSettingsActivity.kt", [
    ("import androidx.preference.PreferenceFragmentCompat",
     "import androidx.preference.PreferenceFragmentCompat\nimport androidx.preference.SwitchPreferenceCompat\nimport io.nekohasekai.sagernet.database.DataStore\nimport io.nekohasekai.sagernet.ui.profile.bindFetchCertSha256"),
    ("""        findPreference<EditTextPreference>("clientKey")!!.apply {
            summaryProvider = PasswordSummaryProvider
        }""",
     """        findPreference<EditTextPreference>("clientKey")!!.apply {
            summaryProvider = PasswordSummaryProvider
        }

        bindFetchCertSha256(
            address = { serverAddress.readStringFromCache() },
            port = { serverPort.readStringFromCache().toIntOrNull() ?: 443 },
            sni = { sni.readStringFromCache() },
            useQuic = false,
        ) { fp ->
            DataStore.profileCacheStore.putString(certificates.cacheName, fp)
            findPreference<EditTextPreference>("certificates")?.text = fp
            DataStore.profileCacheStore.putBoolean(allowInsecure.cacheName, false)
            findPreference<SwitchPreferenceCompat>("allowInsecure")?.isChecked = false
        }"""),
])

patch("app/src/main/java/moe/matsuri/nb4a/proxy/shadowtls/ShadowTLSSettingsActivity.kt", [
    ("import androidx.preference.PreferenceFragmentCompat",
     "import androidx.preference.PreferenceFragmentCompat\nimport androidx.preference.SwitchPreferenceCompat\nimport io.nekohasekai.sagernet.database.DataStore\nimport io.nekohasekai.sagernet.ui.profile.bindFetchCertSha256"),
    ("""        password.preference.apply {
            this as EditTextPreference
            summaryProvider = PasswordSummaryProvider
        }""",
     """        password.preference.apply {
            this as EditTextPreference
            summaryProvider = PasswordSummaryProvider
        }

        bindFetchCertSha256(
            address = { serverAddress.readStringFromCache() },
            port = { serverPort.readStringFromCache().toIntOrNull() ?: 443 },
            sni = { sni.readStringFromCache() },
            useQuic = false,
        ) { fp ->
            DataStore.profileCacheStore.putString(certificates.cacheName, fp)
            findPreference<EditTextPreference>("certificates")?.text = fp
            DataStore.profileCacheStore.putBoolean(allowInsecure.cacheName, false)
            findPreference<SwitchPreferenceCompat>("allowInsecure")?.isChecked = false
        }"""),
])

patch("app/src/main/java/io/nekohasekai/sagernet/ui/profile/JuicitySettingsActivity.kt", [
    ("import androidx.preference.PreferenceFragmentCompat",
     "import androidx.preference.PreferenceFragmentCompat\nimport androidx.preference.SwitchPreferenceCompat"),
    ("""        findPreference<EditTextPreference>(Key.SERVER_PASSWORD)!!.apply {
            summaryProvider = PasswordSummaryProvider
        }""",
     """        findPreference<EditTextPreference>(Key.SERVER_PASSWORD)!!.apply {
            summaryProvider = PasswordSummaryProvider
        }

        // Juicity pins the whole cert chain hash, not the leaf fingerprint.
        bindFetchCertSha256(
            address = { DataStore.serverAddress },
            port = { DataStore.serverPort },
            sni = { DataStore.serverSNI },
            useQuic = true,
            chainHash = true,
        ) { fp ->
            DataStore.serverPinnedCertChainSha256 = fp
            findPreference<EditTextPreference>(Key.SERVER_PINNED_CERT_CHAIN_SHA256)?.text = fp
            DataStore.serverAllowInsecure = false
            findPreference<SwitchPreferenceCompat>(Key.SERVER_ALLOW_INSECURE)?.isChecked = false
        }"""),
])


# 1.1.0.24: "disable SNI" switch for every TLS protocol that lacked it.
# Upstream only TUIC had it. Now: VLESS/VMess/Trojan/HTTP + ShadowTLS
# (StandardV2RayBean), Hysteria1/2, AnyTLS, Juicity, TrustTunnel/MASQUE
# (LxBean overlay). Generation emits tls.disable_sni=true while keeping
# server_name, so the core still verifies the certificate against that
# name, it just does not send SNI in the handshake (lx core behaviour).
# Reality does not support disable_sni (core errors), so it is not
# emitted when a Reality public key is set. Naive is not given a fake
# switch: the core rejects/clears disable_sni on naive outbound.
# Trojan-Go runs through an external plugin core, also left alone.
_sni_anchor = """        <EditTextPreference
            app:icon="@drawable/ic_action_copyright"
            app:key="%s"
            app:title="@string/sni"
            app:useSimpleSummaryProvider="true" />
"""
_sni_switch = """        <SwitchPreferenceCompat
            app:icon="@drawable/ic_baseline_fingerprint_24"
            app:key="%s"
            app:summary="握手不发送 SNI，证书仍按 SNI 域名验证；靠 SNI 分流的服务器可能连不上"
            app:title="@string/tuic_disable_sni" />
"""
for _xml, _sni_key, _key in [
    ("app/src/main/res/xml/standard_v2ray_preferences.xml", "sni", "disableSNI"),
    ("app/src/main/res/xml/anytls_preferences.xml", "sni", "disableSNI"),
    ("app/src/main/res/xml/shadowtls_preferences.xml", "sni", "disableSNI"),
    ("app/src/main/res/xml/hysteria_preferences.xml", "serverSNI", "serverDisableSNI"),
    ("app/src/main/res/xml/juicity_preferences.xml", "serverSNI", "serverDisableSNI"),
]:
    patch(_xml, [(_sni_anchor % _sni_key,
                  (_sni_anchor % _sni_key) + (_sni_switch % _key))])

# --- beans: new disableSNI field, serialization version bump, old data ok
patch("app/src/main/java/io/nekohasekai/sagernet/fmt/v2ray/StandardV2RayBean.java", [
    ("    public Boolean allowInsecure;",
     "    public Boolean allowInsecure;\n\n    public Boolean disableSNI;"),
    ("        if (allowInsecure == null) allowInsecure = false;",
     "        if (allowInsecure == null) allowInsecure = false;\n        if (disableSNI == null) disableSNI = false;"),
    ("        output.writeInt(13);", "        output.writeInt(14);"),
    ("        output.writeInt(realitySupportX25519MLKEM768 == null ? -1 : (realitySupportX25519MLKEM768 ? 1 : 0));",
     "        output.writeInt(realitySupportX25519MLKEM768 == null ? -1 : (realitySupportX25519MLKEM768 ? 1 : 0));\n        // v14\n        output.writeBoolean(disableSNI != null && disableSNI);"),
    ("""        } else {
            realitySupportX25519MLKEM768 = null;
        }""",
     """        } else {
            realitySupportX25519MLKEM768 = null;
        }
        // v14
        disableSNI = version >= 14 && input.readBoolean();"""),
])
patch("app/src/main/java/io/nekohasekai/sagernet/fmt/hysteria/HysteriaBean.java", [
    ("    public Boolean allowInsecure;",
     "    public Boolean allowInsecure;\n    public Boolean disableSNI;"),
    ("        if (allowInsecure == null) allowInsecure = false;",
     "        if (allowInsecure == null) allowInsecure = false;\n        if (disableSNI == null) disableSNI = false;"),
    ("        output.writeInt(9);", "        output.writeInt(10);"),
    ("        output.writeString(pinSha256);",
     "        output.writeString(pinSha256);\n        output.writeBoolean(disableSNI != null && disableSNI);"),
    ("""        if (version >= 9) {
            pinSha256 = input.readString();
        } else {
            pinSha256 = "";
        }""",
     """        if (version >= 9) {
            pinSha256 = input.readString();
        } else {
            pinSha256 = "";
        }
        disableSNI = version >= 10 && input.readBoolean();"""),
])
patch("app/src/main/java/moe/matsuri/nb4a/proxy/anytls/AnyTLSBean.java", [
    ("    public Boolean allowInsecure;",
     "    public Boolean allowInsecure;\n    public Boolean disableSNI;"),
    ("        if (allowInsecure == null) allowInsecure = false;",
     "        if (allowInsecure == null) allowInsecure = false;\n        if (disableSNI == null) disableSNI = false;"),
    ("        output.writeInt(2);", "        output.writeInt(3);"),
    ("        output.writeString(clientKey);",
     "        output.writeString(clientKey);\n        output.writeBoolean(disableSNI != null && disableSNI);"),
    ("""        if (version >= 2) {
            clientCertificate = input.readString();
            clientKey = input.readString();
        } else {
            clientCertificate = "";
            clientKey = "";
        }""",
     """        if (version >= 2) {
            clientCertificate = input.readString();
            clientKey = input.readString();
        } else {
            clientCertificate = "";
            clientKey = "";
        }
        disableSNI = version >= 3 && input.readBoolean();"""),
])
patch("app/src/main/java/io/nekohasekai/sagernet/fmt/juicity/JuicityBean.java", [
    ("    public Boolean allowInsecure;",
     "    public Boolean allowInsecure;\n    public Boolean disableSNI;"),
    ("        if (allowInsecure == null) allowInsecure = false;",
     "        if (allowInsecure == null) allowInsecure = false;\n        if (disableSNI == null) disableSNI = false;"),
    ("        output.writeInt(1);", "        output.writeInt(2);"),
    ("        output.writeBoolean(allowInsecure);",
     "        output.writeBoolean(allowInsecure);\n        output.writeBoolean(disableSNI != null && disableSNI);"),
    ("        allowInsecure = input.readBoolean();",
     "        allowInsecure = input.readBoolean();\n        disableSNI = version >= 2 && input.readBoolean();"),
])

# --- settings pages: bind the switch to the bean field
for _f in ["app/src/main/java/io/nekohasekai/sagernet/ui/profile/StandardV2RaySettingsActivity.kt",
           "app/src/main/java/moe/matsuri/nb4a/proxy/anytls/AnyTLSSettingsActivity.kt",
           "app/src/main/java/moe/matsuri/nb4a/proxy/shadowtls/ShadowTLSSettingsActivity.kt"]:
    patch(_f, [
        ('    private val allowInsecure = pbm.add(PreferenceBinding(Type.Bool, "allowInsecure"))',
         '    private val allowInsecure = pbm.add(PreferenceBinding(Type.Bool, "allowInsecure"))\n    private val disableSNI = pbm.add(PreferenceBinding(Type.Bool, "disableSNI"))'),
    ])
patch("app/src/main/java/io/nekohasekai/sagernet/ui/profile/HysteriaSettingsActivity.kt", [
    ("        DataStore.serverAllowInsecure = allowInsecure",
     "        DataStore.serverAllowInsecure = allowInsecure\n        DataStore.serverDisableSNI = disableSNI ?: false"),
    ("        allowInsecure = DataStore.serverAllowInsecure",
     "        allowInsecure = DataStore.serverAllowInsecure\n        disableSNI = DataStore.serverDisableSNI"),
])
patch("app/src/main/java/io/nekohasekai/sagernet/ui/profile/JuicitySettingsActivity.kt", [
    ("        DataStore.serverAllowInsecure = allowInsecure",
     "        DataStore.serverAllowInsecure = allowInsecure\n        DataStore.serverDisableSNI = disableSNI ?: false"),
    ("        allowInsecure = DataStore.serverAllowInsecure",
     "        allowInsecure = DataStore.serverAllowInsecure\n        disableSNI = DataStore.serverDisableSNI"),
])

# --- config generation: tls.disable_sni, server_name kept for verification
patch("app/src/main/java/io/nekohasekai/sagernet/fmt/v2ray/V2RayFmt.kt", [
    ("        server_name = trimmedSni.takeIf { !it.isNullOrBlank() } ?: bean.serverAddress?.trim()",
     "        server_name = trimmedSni.takeIf { !it.isNullOrBlank() } ?: bean.serverAddress?.trim()\n"
     "        // Reality 不支持 disable_sni（内核会报错），有 Reality 公钥时不生成\n"
     "        disable_sni = bean.disableSNI == true && bean.realityPubKey.isNullOrBlank()"),
    ("""            url.queryParameter("sni")?.let {
                sni = it
            }""",
     """            url.queryParameter("sni")?.let {
                sni = it
            }
            (url.queryParameter("disable_sni") ?: url.queryParameter("disable-sni"))?.let {
                disableSNI = it == "1" || it == "true"
            }"""),
    ("""                if (allowInsecure) {
                    builder.addQueryParameter("allowInsecure", "1")
                }""",
     """                if (allowInsecure) {
                    builder.addQueryParameter("allowInsecure", "1")
                }
                if (disableSNI == true) {
                    builder.addQueryParameter("disable_sni", "1")
                }"""),
])
patch("app/src/main/java/io/nekohasekai/sagernet/fmt/hysteria/HysteriaFmt.kt", [
    # both Hy1 and Hy2 TLS blocks share this exact text; replace() hits both
    ("""                val effectiveSni = bean.sni?.takeIf { it.isNotBlank() } ?: bean.serverAddress
                if (!effectiveSni.isNullOrBlank()) {
                    server_name = effectiveSni
                }""",
     """                val effectiveSni = bean.sni?.takeIf { it.isNotBlank() } ?: bean.serverAddress
                if (!effectiveSni.isNullOrBlank()) {
                    server_name = effectiveSni
                }
                disable_sni = bean.disableSNI == true"""),
    ("""        link.queryParamIgnoreCase("sni", "peer")?.takeIf { it.isNotBlank() }?.also {
            sni = it
        }""",
     """        link.queryParamIgnoreCase("sni", "peer")?.takeIf { it.isNotBlank() }?.also {
            sni = it
        }
        link.queryParamIgnoreCase("disable_sni", "disable-sni")?.also {
            disableSNI = parseBoolFlag(it)
        }"""),
    ("""    if (allowInsecure == true) {
        builder.addQueryParameter("insecure", "1")
    }""",
     """    if (allowInsecure == true) {
        builder.addQueryParameter("insecure", "1")
    }
    if (disableSNI == true) {
        builder.addQueryParameter("disable_sni", "1")
    }"""),
])
patch("app/src/main/java/moe/matsuri/nb4a/proxy/anytls/AnyTLSFmt.kt", [
    ("            server_name = bean.sni.blankAsNull()",
     "            server_name = bean.sni.blankAsNull()\n"
     "            disable_sni = bean.disableSNI == true && bean.realityPubKey.isNullOrBlank()"),
    ("""        sni = link.queryParameter("sni") ?: ""
""",
     """        sni = link.queryParameter("sni") ?: ""
        (link.queryParameter("disable_sni") ?: link.queryParameter("disable-sni"))?.let {
            disableSNI = it == "1" || it == "true"
        }
"""),
    ("""    if (!sni.isNullOrBlank()) {
        builder.addQueryParameter("sni", sni)
    }""",
     """    if (!sni.isNullOrBlank()) {
        builder.addQueryParameter("sni", sni)
    }
    if (disableSNI == true) {
        builder.addQueryParameter("disable_sni", "1")
    }"""),
])
patch("app/src/main/java/io/nekohasekai/sagernet/fmt/juicity/JuicityFmt.kt", [
    ("""            if (bean.sni.isNotBlank()) {
                server_name = bean.sni
            }""",
     """            if (bean.sni.isNotBlank()) {
                server_name = bean.sni
            }
            disable_sni = bean.disableSNI == true"""),
    ("""        link.queryParameter("sni")?.let {
            sni = it
        }""",
     """        link.queryParameter("sni")?.let {
            sni = it
        }
        (link.queryParameter("disable_sni") ?: link.queryParameter("disable-sni"))?.let {
            disableSNI = it == "1" || it == "true"
        }"""),
    ("""    if (allowInsecure) {
        builder.addQueryParameter("allow_insecure", "1")
    }""",
     """    if (allowInsecure) {
        builder.addQueryParameter("allow_insecure", "1")
    }
    if (disableSNI == true) {
        builder.addQueryParameter("disable_sni", "1")
    }"""),
])

# --- sing-box JSON subscription: tls.disable_sni into every TLS bean
patch("app/src/main/java/io/nekohasekai/sagernet/fmt/SingBoxOutboundParser.kt", [
    ("""    enableECH = tls.enableECH
    echConfig = tls.echConfig
    echQueryServerName = tls.echQueryServerName""",
     """    enableECH = tls.enableECH
    echConfig = tls.echConfig
    echQueryServerName = tls.echQueryServerName
    disableSNI = tls.disableSNI"""),
    # hysteria + hysteria2 blocks share this shape
    ("""                sni = tls.sni
                alpn = tls.alpn
                caText = tls.certificates
                allowInsecure = tls.allowInsecure""",
     """                sni = tls.sni
                alpn = tls.alpn
                caText = tls.certificates
                allowInsecure = tls.allowInsecure
                disableSNI = tls.disableSNI"""),
    ("""                if (tls.enableECH) echConfig = tls.echConfig
                allowInsecure = tls.allowInsecure""",
     """                if (tls.enableECH) echConfig = tls.echConfig
                allowInsecure = tls.allowInsecure
                disableSNI = tls.disableSNI"""),
    ("""            allowInsecure = tls?.allowInsecure ?: json.optBoolean("insecure", false)
            pinnedCertchainSha256""",
     """            allowInsecure = tls?.allowInsecure ?: json.optBoolean("insecure", false)
            disableSNI = tls?.disableSNI ?: false
            pinnedCertchainSha256"""),
])

# TUIC block already had disableSNI; the shared-shape patch above added a
# duplicate line there, collapse it.
patch("app/src/main/java/io/nekohasekai/sagernet/fmt/SingBoxOutboundParser.kt", [
    ("                disableSNI = tls.disableSNI\n                disableSNI = tls.disableSNI",
     "                disableSNI = tls.disableSNI"),
])

# --- Clash YAML subscription: disable-sni
patch("app/src/main/java/io/nekohasekai/sagernet/group/RawUpdater.kt", [
    ("""                                sni = proxy["sni"]?.toString()
                                name = proxy["name"]?.toString()
                                allowInsecure = parseYamlBool(proxy["skip-cert-verify"])""",
     """                                sni = proxy["sni"]?.toString()
                                name = proxy["name"]?.toString()
                                allowInsecure = parseYamlBool(proxy["skip-cert-verify"])
                                disableSNI = parseYamlBool(proxy["disable-sni"])"""),
    ("""                                    "servername", "sni" -> bean.sni = opt.value?.toString()""",
     """                                    "servername", "sni" -> bean.sni = opt.value?.toString()

                                    "disable-sni" -> bean.disableSNI =
                                        parseYamlBool(opt.value)"""),
    ("""                                    "sni" -> bean.sni = opt.value.toString()
                                    "skip-cert-verify" -> bean.allowInsecure =
                                        parseYamlBool(opt.value)

                                    "alpn" -> {
                                        val alpn = (opt.value as? (List<String>))
                                        bean.alpn = alpn?.joinToString("\\n")
                                    }
                                    "client-certificate\"""",
     """                                    "sni" -> bean.sni = opt.value.toString()
                                    "disable-sni" -> bean.disableSNI =
                                        parseYamlBool(opt.value)
                                    "skip-cert-verify" -> bean.allowInsecure =
                                        parseYamlBool(opt.value)

                                    "alpn" -> {
                                        val alpn = (opt.value as? (List<String>))
                                        bean.alpn = alpn?.joinToString("\\n")
                                    }
                                    "client-certificate\""""),
    # hysteria1 + hysteria2 share sni/skip shape with following ca-str
    ("""                                    "skip-cert-verify" -> bean.allowInsecure =
                                        parseYamlBool(opt.value)

                                    "ca-str\"""",
     """                                    "skip-cert-verify" -> bean.allowInsecure =
                                        parseYamlBool(opt.value)

                                    "disable-sni" -> bean.disableSNI =
                                        parseYamlBool(opt.value)

                                    "ca-str\""""),
    ("""                                    "sni", "servername" -> bean.sni = opt.value.toString()
                                    "skip-cert-verify" -> bean.allowInsecure = parseYamlBool(opt.value)""",
     """                                    "sni", "servername" -> bean.sni = opt.value.toString()
                                    "disable-sni" -> bean.disableSNI = parseYamlBool(opt.value)
                                    "skip-cert-verify" -> bean.allowInsecure = parseYamlBool(opt.value)"""),
    ("""                                    "sni", "host" -> bean.sni = opt.value.toString()""",
     """                                    "sni", "host" -> bean.sni = opt.value.toString()
                                    "disable-sni" -> bean.disableSNI = parseYamlBool(opt.value)"""),
])


PY

# Overlay: new files that upstream does not have (lx protocol entries)
rsync -a bootstrap/overlay/ ./

echo ">> Writing NekoPro README"
cat > README.md <<'EOF'
<div align="center">
  <img src="docs/logo.png" alt="NekoPro logo" width="120" />
  <h1>适用于安卓系统的 NekoPro</h1>
  <p><strong>把连接、路由与诊断，收进一个简洁的 Android 客户端。</strong></p>
  <p>基于 OwnBox，换装 sing-box-lx 内核；管理节点与订阅，按应用和规则分流，测试直连与代理网络。</p>
  <p>
    <a href="https://github.com/MoonlitNeko/NekoProForAndroid/releases"><img src="https://img.shields.io/github/v/release/MoonlitNeko/NekoProForAndroid?display_name=tag&style=flat-square&color=20BFD0" alt="GitHub Release" /></a>
    <a href="https://github.com/MoonlitNeko/NekoProForAndroid/blob/main/LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-64748B?style=flat-square" alt="GPL-3.0 License" /></a>
    <a href="https://github.com/MoonlitNeko/NekoProForAndroid/stargazers"><img src="https://img.shields.io/github/stars/MoonlitNeko/NekoProForAndroid?style=flat-square&color=526D9A" alt="GitHub Stars" /></a>
    <a href="https://github.com/MoonlitNeko/NekoProForAndroid/releases"><img src="https://img.shields.io/github/downloads/MoonlitNeko/NekoProForAndroid/total?style=flat-square" alt="GitHub Downloads" /></a>
  </p>
  <p>
    <a href="https://github.com/MoonlitNeko/NekoProForAndroid">GitHub 仓库</a> ·
    <a href="https://t.me/Nekoboxmax">Telegram 频道</a> ·
    <a href="https://github.com/MoonlitNeko/NekoProForAndroid/releases/latest">下载正式版</a>
  </p>
</div>

---

## 项目简介

**NekoPro for Android** 是一款面向 Android 的网络工具客户端，在 [OwnBox](https://github.com/Own716/OwnBoxForAndroid) 的基础上打造，并将内核替换为 [sing-box-lx](https://github.com/Leadaxe/sing-box-lx)（在官方 sing-box 之上扩展 XHTTP、AmneziaWG 3.x、MASQUE 等能力）。

围绕代理配置、连接管理、流量路由和网络诊断提供图形化界面，帮助用户管理自己的节点与订阅、调整分流策略，并检查常见网络服务的连通状态。

NekoPro 是客户端软件，**不内置或销售第三方代理订阅，也不提供代理节点**。用户需要自行准备合法、可信的服务配置。

| 项目 | 说明 |
|:--|:--|
| 上游基线 | OwnBox 26.12.12（`1afa21c`） |
| 内核 | sing-box-lx `v1.15.0-lx.1-rc.9`（sing-box 1.15 基线，已启用 XHTTP） |
| 额外协议 | TrustTunnel、MASQUE（WARP）、OpenVPN、OpenConnect、IKEv2 等（在 OwnBox 能力之上扩展） |
| 包名 | `com.nekomax.app`（与 OwnBox 的 `com.ownbox.app` 独立，可并存安装） |
| 版本号 | 自有 **V1.x** 体系（V1.0、V1.1.0.1、V1.1.0.2…），`versionCode` 自 640 起递增，与 OwnBox 版本号无关 |
| 许可 | GPL-3.0，与 OwnBox 相同；保留上游版权声明 |

### [v1.1.0.2 正式版](https://github.com/MoonlitNeko/NekoProForAndroid/releases/tag/v1.1.0.2)

首个正式发布：OwnBox 基线 + sing-box-lx 内核（含 XHTTP）。请从 Releases 下载与设备架构匹配的安装包。

[下载最新正式版](https://github.com/MoonlitNeko/NekoProForAndroid/releases/latest) · [查看全部版本](https://github.com/MoonlitNeko/NekoProForAndroid/releases)

### 项目入口

| 资源 | 地址 |
|:--|:--|
| GitHub 仓库 | [MoonlitNeko/NekoProForAndroid](https://github.com/MoonlitNeko/NekoProForAndroid) |
| Releases 下载 | [GitHub Releases](https://github.com/MoonlitNeko/NekoProForAndroid/releases) |
| Telegram 频道 | [@Nekoboxmax](https://t.me/Nekoboxmax) |
| 问题反馈 | [GitHub Issues](https://github.com/MoonlitNeko/NekoProForAndroid/issues) |
| 上游 OwnBox | [Own716/OwnBoxForAndroid](https://github.com/Own716/OwnBoxForAndroid) |
| 内核 sing-box-lx | [Leadaxe/sing-box-lx](https://github.com/Leadaxe/sing-box-lx) |

## 核心功能展示

<table>
  <tr>
    <td width="50%" valign="top">
      <strong>连接与速度测试</strong><br />
      <sub>支持 URL 测试、TCP Ping、网速测试等。可查看延迟、抖动及历史结果，便于筛选可用节点。</sub>
    </td>
    <td width="50%" valign="top">
      <strong>网络诊断中心</strong><br />
      <sub>检查常用服务连通性，查询节点入口与落地 IP，使用 DNS、路由追踪等手段定位问题。</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <strong>智能分流与路由</strong><br />
      <sub>支持应用、域名与 IP 维度的分流配置，提供规则编辑、规则集与分应用代理入口。</sub>
    </td>
    <td width="50%" valign="top">
      <strong>配置备份与恢复</strong><br />
      <sub>支持配置导入导出及 WebDAV 等备份能力，便于迁移与保存配置。</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <strong>策略组与连接管理</strong><br />
      <sub>支持自动选择、故障转移和手动锁定，可查看代理链路与策略组实时状态。</sub>
    </td>
    <td width="50%" valign="top">
      <strong>内核与协议扩展</strong><br />
      <sub>sing-box-lx + XHTTP；并扩展 TrustTunnel、MASQUE、OpenVPN、OpenConnect、IKEv2 等入口。</sub>
    </td>
  </tr>
</table>

## 下载与安装

请优先通过 **[GitHub Releases 官方发布页](https://github.com/MoonlitNeko/NekoProForAndroid/releases/latest)** 下载。发布页会列出当前版本说明、安装包和可用的校验信息。

当前正式 Release 通常提供以下架构的安装包（以发布页实际附件为准）：

| 架构 | 适用设备 | 建议 |
|:--|:--|:--|
| `arm64-v8a` | 大多数现代 Android 手机和平板 | 一般手机优先选择 |
| `armeabi-v7a` | 部分较旧的 32 位 ARM 设备 | 确认设备 ABI 后选择 |
| `x86_64` / `x86` | 模拟器或 x86 设备 | 按模拟器架构选择 |

### 安装步骤

1. 打开 [Releases 最新发布页](https://github.com/MoonlitNeko/NekoProForAndroid/releases/latest)。
2. 阅读当前版本说明，下载与设备 CPU 架构匹配的 APK。
3. 按 Android 系统提示完成安装；如系统要求，允许当前安装来源安装应用。
4. 首次启动并导入自己的节点或订阅配置。建立 VPN 连接时，按系统弹窗授予 VPN 连接权限。
5. 如遇到连接问题，先运行节点测试或网络诊断，再按下方说明提交反馈。

> 从旧版本升级前，建议先备份配置。请核对发布页提供的校验信息后再安装。

## 使用与问题反馈

### 提交问题前建议准备

如遇到可复现的异常或功能问题，请通过 [GitHub Issues](https://github.com/MoonlitNeko/NekoProForAndroid/issues) 提交。建议尽量附上以下信息，便于定位问题：

- NekoPro 版本号，以及安装包来源（正式版 / 预览版）。
- Android 版本、设备型号与 CPU 架构。
- 当前网络类型（Wi-Fi / 移动网络）、代理模式和相关路由设置。
- 具体复现步骤、预期结果、实际结果及必要的脱敏日志。

**请勿在公开 Issue 或群聊中粘贴完整订阅链接、节点密码、UUID、访问令牌、私钥、账号密码、WebDAV 凭据或其他敏感信息。**

问题反馈：[GitHub Issues](https://github.com/MoonlitNeko/NekoProForAndroid/issues) · 频道交流：[Telegram @Nekoboxmax](https://t.me/Nekoboxmax)

## 安全与免责声明

1. **下载来源：** 请优先从本仓库的 [GitHub Releases](https://github.com/MoonlitNeko/NekoProForAndroid/releases) 获取安装包，并核对发布页提供的校验信息。不要安装来源不明的二次打包版本。
2. **第三方服务：** NekoPro 不内置、不销售、不担保任何第三方代理订阅、节点或账号。若用户自行选用第三方服务，其真实性、质量、价格与售后均由该服务独立负责。
3. **网络与账号风险：** 代理连接、访问速度与服务可用性会受到设备、网络、服务端策略和地区规则影响。诊断结果仅供参考，不保证账号访问或内容可达。
4. **合规使用：** 用户应遵守所在地区适用法律法规、目标网站或平台服务条款及第三方服务规则，并自行承担配置与连接行为所产生的责任。
5. **开源许可与上游关系：** 本项目采用 [GNU General Public License v3.0](https://github.com/MoonlitNeko/NekoProForAndroid/blob/main/LICENSE)。NekoPro **不隶属于** OwnBox 或 sing-box-lx 原作者；使用、修改或再分发前，请阅读本许可证及上游组件的许可要求。

---

<div align="center">
  <strong>NekoPro · Connect clearly. Diagnose confidently.</strong><br />
  <sub>如果 NekoPro 对你有帮助，欢迎点亮 Star、提交反馈或加入 Telegram 频道。</sub>
</div>

<details>
  <summary><strong>English — Show the English overview</strong></summary>

  ## NekoPro for Android

  NekoPro is an Android networking utility and proxy client based on [OwnBox](https://github.com/Own716/OwnBoxForAndroid), with the core replaced by [sing-box-lx](https://github.com/Leadaxe/sing-box-lx) (XHTTP, AmneziaWG 3.x, MASQUE, and more).

  ### Highlights

  - Upstream base: OwnBox 26.12.12
  - Core: sing-box-lx `v1.15.0-lx.1-rc.9` with XHTTP enabled
  - Extra protocol entries: TrustTunnel, MASQUE (WARP), OpenVPN, OpenConnect, IKEv2
  - Package `com.nekomax.app` — installs side by side with OwnBox
  - Versioning: independent **V1.x** scheme (1.1.0.x increments) (not OwnBox numbers)

  ### Download

  Get the current official build from [GitHub Releases](https://github.com/MoonlitNeko/NekoProForAndroid/releases/latest). Choose the APK matching your device ABI.

  ### Important notes

  NekoPro is a client application. It does not bundle or sell third-party proxy subscriptions or nodes. Network performance depends on the device, network, remote server and service-side policies.

  Licensed under [GPL-3.0](https://github.com/MoonlitNeko/NekoProForAndroid/blob/main/LICENSE). Not affiliated with the OwnBox or sing-box-lx authors.

  ### Links

  - [Repository](https://github.com/MoonlitNeko/NekoProForAndroid)
  - [Releases](https://github.com/MoonlitNeko/NekoProForAndroid/releases)
  - [Telegram](https://t.me/Nekoboxmax)
  - [Issues](https://github.com/MoonlitNeko/NekoProForAndroid/issues)

</details>
EOF

echo ">> Import + patches done"
git status --short | head -n 50
