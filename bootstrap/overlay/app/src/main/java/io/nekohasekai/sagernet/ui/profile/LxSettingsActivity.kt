package io.nekohasekai.sagernet.ui.profile

import android.os.Bundle
import androidx.preference.EditTextPreference
import androidx.preference.PreferenceFragmentCompat
import androidx.preference.SwitchPreferenceCompat
import io.nekohasekai.sagernet.database.DataStore
import io.nekohasekai.sagernet.Key
import io.nekohasekai.sagernet.R
import io.nekohasekai.sagernet.database.preference.EditTextPreferenceModifiers
import io.nekohasekai.sagernet.fmt.lx.LxBean
import io.nekohasekai.sagernet.ktx.applyDefaultValues
import moe.matsuri.nb4a.proxy.PreferenceBinding
import moe.matsuri.nb4a.proxy.PreferenceBindingManager
import moe.matsuri.nb4a.proxy.Type

abstract class LxSettingsActivity(
    private val protocol: String,
    private val preferencesRes: Int,
) : ProfileSettingsActivity<LxBean>() {

    override fun createEntity() = LxBean().apply { this.protocol = this@LxSettingsActivity.protocol }.applyDefaultValues()

    private val pbm = PreferenceBindingManager()
    private val name = pbm.add(PreferenceBinding(Type.Text, "name"))
    private val serverAddress = pbm.add(PreferenceBinding(Type.Text, "serverAddress"))
    private val serverPort = pbm.add(PreferenceBinding(Type.TextToInt, "serverPort"))
    private val username = pbm.add(PreferenceBinding(Type.Text, "username"))
    private val password = pbm.add(PreferenceBinding(Type.Text, "password"))
    private val sni = pbm.add(PreferenceBinding(Type.Text, "sni"))
    private val insecure = pbm.add(PreferenceBinding(Type.Bool, "insecure"))
    private val quic = pbm.add(PreferenceBinding(Type.Bool, "quic"))
    private val network = pbm.add(PreferenceBinding(Type.Text, "network"))
    private val privateKey = pbm.add(PreferenceBinding(Type.Text, "privateKey"))
    private val publicKey = pbm.add(PreferenceBinding(Type.Text, "publicKey"))
    private val localAddress = pbm.add(PreferenceBinding(Type.Text, "localAddress"))
    private val mtu = pbm.add(PreferenceBinding(Type.TextToInt, "mtu"))
    private val flavor = pbm.add(PreferenceBinding(Type.Text, "flavor"))
    private val authGroup = pbm.add(PreferenceBinding(Type.Text, "authGroup"))
    private val cookie = pbm.add(PreferenceBinding(Type.Text, "cookie"))
    private val certificate = pbm.add(PreferenceBinding(Type.Text, "certificate"))
    private val clientCertificate = pbm.add(PreferenceBinding(Type.Text, "clientCertificate"))
    private val clientKey = pbm.add(PreferenceBinding(Type.Text, "clientKey"))
    private val controlWrapType = pbm.add(PreferenceBinding(Type.Text, "controlWrapType"))
    private val controlWrapKey = pbm.add(PreferenceBinding(Type.Text, "controlWrapKey"))
    private val preSharedKey = pbm.add(PreferenceBinding(Type.Text, "preSharedKey"))
    private val localId = pbm.add(PreferenceBinding(Type.Text, "localId"))
    private val remoteId = pbm.add(PreferenceBinding(Type.Text, "remoteId"))
    private val certSha256 = pbm.add(PreferenceBinding(Type.Text, "certSha256"))
    private val disableSNI = pbm.add(PreferenceBinding(Type.Bool, "disableSNI"))
    private val extraJson = pbm.add(PreferenceBinding(Type.Text, "extraJson"))

    override fun LxBean.init() {
        protocol = this@LxSettingsActivity.protocol
        pbm.writeToCacheAll(this)
    }

    override fun LxBean.serialize() {
        pbm.fromCacheAll(this)
        protocol = this@LxSettingsActivity.protocol
    }

    override fun PreferenceFragmentCompat.createPreferences(
        savedInstanceState: Bundle?,
        rootKey: String?,
    ) {
        addPreferencesFromResource(preferencesRes)
        findPreference<EditTextPreference>(Key.SERVER_PORT)?.apply {
            setOnBindEditTextListener(EditTextPreferenceModifiers.Port)
        }
        listOf("password", "privateKey", "clientKey", "preSharedKey", "cookie").forEach { key ->
            findPreference<EditTextPreference>(key)?.summaryProvider = PasswordSummaryProvider
        }
        // TrustTunnel/MASQUE: fetch cert fingerprint (QUIC for MASQUE,
        // TrustTunnel follows its HTTP/3 toggle).
        bindFetchCertSha256(
            address = { serverAddress.readStringFromCache() },
            port = { serverPort.readStringFromCache().toIntOrNull() ?: 443 },
            sni = { sni.readStringFromCache() },
            useQuic = protocol == "masque" || quic.readBoolFromCache(),
        ) { fp ->
            DataStore.profileCacheStore.putString(certSha256.cacheName, fp)
            findPreference<EditTextPreference>("certSha256")?.text = fp
            DataStore.profileCacheStore.putBoolean(insecure.cacheName, false)
            findPreference<SwitchPreferenceCompat>("insecure")?.isChecked = false
        }
    }
}

class TrustTunnelSettingsActivity :
    LxSettingsActivity("trusttunnel", R.xml.trusttunnel_preferences)

class MasqueSettingsActivity :
    LxSettingsActivity("masque", R.xml.masque_preferences)

class OpenVpnSettingsActivity :
    LxSettingsActivity("openvpn", R.xml.openvpn_preferences)

class OpenConnectSettingsActivity :
    LxSettingsActivity("openconnect", R.xml.openconnect_preferences)

class Ikev2SettingsActivity :
    LxSettingsActivity("ikev2", R.xml.ikev2_preferences)
