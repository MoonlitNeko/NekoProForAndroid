package io.nekohasekai.sagernet.ui.profile

import android.widget.Toast
import androidx.preference.Preference
import androidx.preference.PreferenceFragmentCompat
import io.nekohasekai.sagernet.ktx.runOnIoDispatcher
import io.nekohasekai.sagernet.ktx.runOnMainDispatcher
import libcore.Libcore

/** Wire a "获取证书指纹" preference: fetch leaf cert SHA-256 and hand it back. */
fun PreferenceFragmentCompat.bindFetchCertSha256(
    key: String = "fetchCertSha256",
    address: () -> String,
    port: () -> Int,
    sni: () -> String,
    useQuic: Boolean,
    chainHash: Boolean = false,
    onFetched: (String) -> Unit,
) {
    val pref = findPreference<Preference>(key) ?: return
    pref.setOnPreferenceClickListener {
        val addr = address().trim()
        val p = port()
        if (addr.isEmpty() || p !in 1..65535) {
            Toast.makeText(requireContext(), "先填服务器地址和端口", Toast.LENGTH_SHORT).show()
            return@setOnPreferenceClickListener true
        }
        pref.isEnabled = false
        pref.summary = "正在获取…"
        runOnIoDispatcher {
            val result = runCatching {
                if (chainHash) Libcore.fetchCertChainSha256(addr, p, sni().trim(), useQuic)
                else Libcore.fetchCertSha256(addr, p, sni().trim(), useQuic)
            }.getOrElse { "ERROR: ${it.message}" }
            runOnMainDispatcher {
                pref.isEnabled = true
                if (result.startsWith("ERROR:")) {
                    pref.summary = "获取失败：${result.removePrefix("ERROR:").trim()}"
                    Toast.makeText(requireContext(), "证书指纹获取失败", Toast.LENGTH_SHORT).show()
                } else {
                    pref.summary = result
                    onFetched(result)
                    Toast.makeText(requireContext(), "证书指纹获取成功", Toast.LENGTH_SHORT).show()
                }
            }
        }
        true
    }
}
