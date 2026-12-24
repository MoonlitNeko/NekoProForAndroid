package io.nekohasekai.sagernet.fmt.lx

import io.nekohasekai.sagernet.database.DataStore
import io.nekohasekai.sagernet.fmt.hysteria.normalizeHysteriaPinSha256
import io.nekohasekai.sagernet.ktx.applyDefaultValues
import io.nekohasekai.sagernet.ktx.wrapIPV6Host
import moe.matsuri.nb4a.SingBoxOptions
import moe.matsuri.nb4a.utils.JavaUtil
import java.net.URLDecoder
import java.net.URLEncoder

// Link format (simple, Throne-style for TrustTunnel):
//   tt://user:pass@host:port?sni=..&quic=true#name        (also trusttunnel://)
//   masque://host:port?private_key=..&public_key=..&address=..#name
//   openvpn://user:pass@host:port?network=udp#name
//   openconnect://user:pass@host:port?flavor=anyconnect#name
//   ikev2://user:pass@host:port?psk=..&remote_id=..#name
fun parseLxLink(url: String): LxBean {
    val scheme = url.substringBefore("://").lowercase()
    val protocol = when (scheme) {
        "tt", "trusttunnel" -> "trusttunnel"
        else -> scheme
    }
    var rest = url.substringAfter("://")
    var name = ""
    val hashIdx = rest.indexOf('#')
    if (hashIdx >= 0) {
        name = URLDecoder.decode(rest.substring(hashIdx + 1), "UTF-8")
        rest = rest.substring(0, hashIdx)
    }
    var query = ""
    val qIdx = rest.indexOf('?')
    if (qIdx >= 0) {
        query = rest.substring(qIdx + 1)
        rest = rest.substring(0, qIdx)
    }
    rest = rest.trimEnd('/')
    var username = ""
    var password = ""
    val atIdx = rest.lastIndexOf('@')
    if (atIdx >= 0) {
        val userInfo = rest.substring(0, atIdx)
        rest = rest.substring(atIdx + 1)
        val colon = userInfo.indexOf(':')
        if (colon >= 0) {
            username = URLDecoder.decode(userInfo.substring(0, colon), "UTF-8")
            password = URLDecoder.decode(userInfo.substring(colon + 1), "UTF-8")
        } else {
            username = URLDecoder.decode(userInfo, "UTF-8")
        }
    }
    var host = rest
    var port: Int? = null
    if (rest.startsWith("[")) {
        val end = rest.indexOf(']')
        host = rest.substring(1, end)
        val tail = rest.substring(end + 1)
        if (tail.startsWith(":")) port = tail.substring(1).toIntOrNull()
    } else {
        val colon = rest.lastIndexOf(':')
        if (colon >= 0) {
            port = rest.substring(colon + 1).toIntOrNull()
            if (port != null) host = rest.substring(0, colon)
        }
    }
    val params = HashMap<String, String>()
    query.split('&').filter { it.isNotBlank() }.forEach {
        val kv = it.split('=', limit = 2)
        params[kv[0]] = if (kv.size > 1) URLDecoder.decode(kv[1], "UTF-8") else ""
    }
    return LxBean().apply {
        this.protocol = protocol
        serverAddress = host
        serverPort = port
        this.name = name
        this.username = params["username"] ?: username
        this.password = params["password"] ?: password
        sni = params["sni"] ?: params["server_name"] ?: ""
        insecure = params["insecure"] == "true" || params["allow_insecure"] == "true"
        certSha256 = params["pcs"] ?: params["pinSHA256"] ?: params["cert_sha256"] ?: ""
        disableSNI = params["disable_sni"] == "true" || params["disable_sni"] == "1"
        if (certSha256.isNotBlank()) insecure = false
        quic = params["quic"] == "true"
        network = params["network"] ?: ""
        privateKey = params["private_key"] ?: ""
        publicKey = params["public_key"] ?: params["peer_public_key"] ?: ""
        localAddress = params["address"] ?: ""
        mtu = params["mtu"]?.toIntOrNull() ?: 0
        flavor = params["flavor"] ?: "anyconnect"
        authGroup = params["auth_group"] ?: ""
        preSharedKey = params["psk"] ?: params["pre_shared_key"] ?: ""
        localId = params["local_id"] ?: ""
        remoteId = params["remote_id"] ?: ""
    }.applyDefaultValues()
}

fun LxBean.toUri(): String {
    val scheme = if (protocol == "trusttunnel") "tt" else protocol
    val sb = StringBuilder()
    sb.append(scheme).append("://")
    if (username.isNotBlank()) {
        sb.append(URLEncoder.encode(username, "UTF-8"))
        if (password.isNotBlank()) sb.append(':').append(URLEncoder.encode(password, "UTF-8"))
        sb.append('@')
    }
    sb.append(serverAddress.wrapIPV6Host()).append(':').append(serverPort)
    val params = mutableListOf<String>()
    fun add(key: String, value: String?) {
        if (!value.isNullOrBlank()) params.add("$key=" + URLEncoder.encode(value, "UTF-8"))
    }
    add("sni", sni)
    add("pcs", certSha256)
    if (insecure) params.add("insecure=true")
    if (disableSNI) params.add("disable_sni=true")
    if (quic) params.add("quic=true")
    add("network", network)
    add("private_key", privateKey)
    add("public_key", publicKey)
    add("address", localAddress)
    if ((mtu ?: 0) > 0) params.add("mtu=$mtu")
    if (protocol == "openconnect") add("flavor", flavor)
    add("auth_group", authGroup)
    add("psk", preSharedKey)
    add("local_id", localId)
    add("remote_id", remoteId)
    if (params.isNotEmpty()) sb.append('?').append(params.joinToString("&"))
    if (name.isNotBlank()) sb.append('#').append(URLEncoder.encode(name, "UTF-8"))
    return sb.toString()
}

private fun pemLines(text: String): List<String> =
    text.lines().map { it.trim() }.filter { it.isNotEmpty() }

private fun LxBean.tlsMap(defaultSni: String = ""): Map<String, Any?> {
    val tls = LinkedHashMap<String, Any?>()
    tls["enabled"] = true
    val serverName = sni.ifBlank { defaultSni }
    if (serverName.isNotBlank()) tls["server_name"] = serverName
    if (disableSNI) tls["disable_sni"] = true
    val pinned = if (runCatching { DataStore.certSha256Pinning }.getOrDefault(true)) {
        normalizeHysteriaPinSha256(certSha256)
    } else {
        emptyList()
    }
    if (pinned.isNotEmpty()) {
        tls["certificate_sha256"] = pinned
        // 禁用 SNI + 指纹：insecure+pinning，避免内核拿 IP 验证书失败
        if (disableSNI) tls["insecure"] = true
    } else if (insecure) {
        tls["insecure"] = true
    }
    return tls
}

// Returns a SingBoxOption ready for ConfigBuilder: CustomSingBoxOption for
// outbound protocols, generic Endpoint (fields in _hack_config_map) for
// endpoint protocols. ConfigBuilder injects tag/detour/etc afterwards.
fun buildSingBoxOutboundLxBean(bean: LxBean): SingBoxOptions.SingBoxOption {
    val map = LinkedHashMap<String, Any?>()
    val isEndpoint: Boolean
    when (bean.protocol) {
        "trusttunnel" -> {
            isEndpoint = false
            map["type"] = "trusttunnel"
            map["server"] = bean.serverAddress
            map["server_port"] = bean.serverPort
            map["username"] = bean.username
            map["password"] = bean.password
            if (bean.network.isNotBlank()) map["network"] = bean.network
            if (bean.quic) map["quic"] = true
            val tls = LinkedHashMap(bean.tlsMap(bean.serverAddress))
            if (!bean.quic) {
                tls["utls"] = mapOf("enabled" to true, "fingerprint" to "chrome")
            }
            map["tls"] = tls
        }
        "masque" -> {
            // sing-box-lx rc.9 removed the masque outbound; WARP MASQUE is
            // the masque-client endpoint (profile/private_key/public_key/
            // address). Plain IPs get host prefixes, as address is prefixes.
            isEndpoint = true
            map["type"] = "masque-client"
            map["server"] = bean.serverAddress
            map["server_port"] = bean.serverPort
            map["profile"] = "cloudflare"
            map["private_key"] = bean.privateKey
            map["public_key"] = bean.publicKey
            val addresses = bean.localAddress.split(',').map { it.trim() }
                .filter { it.isNotEmpty() }
                .map { addr ->
                    when {
                        addr.contains('/') -> addr
                        addr.contains(':') -> "$addr/128"
                        else -> "$addr/32"
                    }
                }
            if (addresses.isNotEmpty()) map["address"] = addresses
            if ((bean.mtu ?: 0) > 0) map["mtu"] = bean.mtu
            if (bean.sni.isNotBlank() || bean.insecure || bean.certSha256.isNotBlank() || bean.disableSNI) map["tls"] = bean.tlsMap()
        }
        "openvpn" -> {
            isEndpoint = true
            map["type"] = "openvpn-client"
            map["server"] = bean.serverAddress
            map["server_port"] = bean.serverPort
            if (bean.network.isNotBlank()) map["network"] = bean.network
            if (bean.username.isNotBlank()) map["username"] = bean.username
            if (bean.password.isNotBlank()) map["password"] = bean.password
            if ((bean.mtu ?: 0) > 0) map["mtu"] = bean.mtu
            val tls = LinkedHashMap<String, Any?>()
            if (bean.certificate.isNotBlank()) tls["certificate"] = pemLines(bean.certificate)
            if (bean.clientCertificate.isNotBlank()) tls["client_certificate"] = pemLines(bean.clientCertificate)
            if (bean.clientKey.isNotBlank()) tls["client_key"] = pemLines(bean.clientKey)
            if (bean.sni.isNotBlank()) tls["server_name"] = bean.sni
            if (bean.controlWrapType.isNotBlank() && bean.controlWrapKey.isNotBlank()) {
                tls["control_wrap"] = mapOf(
                    "type" to bean.controlWrapType,
                    "key" to pemLines(bean.controlWrapKey),
                )
            }
            map["tls"] = tls
        }
        "openconnect" -> {
            isEndpoint = true
            map["type"] = "openconnect"
            map["server"] = if (bean.serverPort != null && bean.serverPort != 443) {
                "${bean.serverAddress}:${bean.serverPort}"
            } else bean.serverAddress
            if (bean.flavor.isNotBlank()) map["flavor"] = bean.flavor
            if (bean.username.isNotBlank()) map["username"] = bean.username
            if (bean.password.isNotBlank()) map["password"] = bean.password
            if (bean.authGroup.isNotBlank()) map["auth_group"] = bean.authGroup
            if (bean.cookie.isNotBlank()) map["cookie"] = bean.cookie
            if ((bean.mtu ?: 0) > 0) map["mtu"] = bean.mtu
            if (bean.sni.isNotBlank() || bean.insecure || bean.certificate.isNotBlank()) {
                val tls = LinkedHashMap<String, Any?>()
                if (bean.insecure) tls["insecure"] = true
                if (bean.sni.isNotBlank()) tls["server_name"] = bean.sni
                if (bean.certificate.isNotBlank()) tls["certificate_authority"] = pemLines(bean.certificate)
                if (bean.clientCertificate.isNotBlank()) tls["client_certificate"] = pemLines(bean.clientCertificate)
                if (bean.clientKey.isNotBlank()) tls["client_key"] = pemLines(bean.clientKey)
                map["tls"] = tls
            }
        }
        "ikev2" -> {
            isEndpoint = true
            map["type"] = "ikev2-client"
            map["server"] = bean.serverAddress
            map["server_port"] = bean.serverPort
            if (bean.username.isNotBlank()) map["username"] = bean.username
            if (bean.password.isNotBlank()) map["password"] = bean.password
            if (bean.preSharedKey.isNotBlank()) map["pre_shared_key"] = bean.preSharedKey
            if (bean.certificate.isNotBlank()) map["certificate"] = pemLines(bean.certificate)
            if (bean.clientCertificate.isNotBlank()) map["client_certificate"] = pemLines(bean.clientCertificate)
            if (bean.clientKey.isNotBlank()) map["client_key"] = pemLines(bean.clientKey)
            if (bean.localId.isNotBlank()) map["local_id"] = bean.localId
            if (bean.remoteId.isNotBlank()) map["remote_id"] = bean.remoteId
            if ((bean.mtu ?: 0) > 0) map["mtu"] = bean.mtu
        }
        else -> throw IllegalStateException("Unknown lx protocol ${bean.protocol}")
    }
    if (bean.extraJson.isNotBlank()) {
        @Suppress("UNCHECKED_CAST")
        val extra = JavaUtil.gson.fromJson(bean.extraJson, Map::class.java) as? Map<String, Any?>
        extra?.forEach { (k, v) -> map[k] = v }
    }
    return if (isEndpoint) {
        SingBoxOptions.Endpoint().apply {
            type = map["type"] as String
            _hack_config_map.putAll(map)
        }
    } else {
        SingBoxOptions.CustomSingBoxOption(JavaUtil.gson.toJson(map))
    }
}
