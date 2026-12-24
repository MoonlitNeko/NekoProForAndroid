package io.nekohasekai.sagernet.fmt.lx;

import androidx.annotation.NonNull;

import com.esotericsoftware.kryo.io.ByteBufferInput;
import com.esotericsoftware.kryo.io.ByteBufferOutput;

import org.jetbrains.annotations.NotNull;

import io.nekohasekai.sagernet.fmt.AbstractBean;
import io.nekohasekai.sagernet.fmt.KryoConverters;

// Generic bean for sing-box-lx protocols that OwnBox has no native entry for:
// trusttunnel (outbound), masque / openvpn / openconnect / ikev2 (endpoint).
// One bean class + one DB column, distinguished by `protocol`.
public class LxBean extends AbstractBean {

    public String protocol; // trusttunnel, masque, openvpn, openconnect, ikev2
    public String username;
    public String password;
    public String sni;
    public Boolean insecure;
    public Boolean quic; // trusttunnel: HTTP/3
    public String network; // openvpn: udp/tcp; trusttunnel: tcp/udp
    public String privateKey; // masque WARP
    public String publicKey; // masque WARP peer public key
    public String localAddress; // masque tunnel address, comma separated
    public Integer mtu;
    public String flavor; // openconnect flavor
    public String authGroup; // openconnect
    public String cookie; // openconnect
    public String certificate; // CA PEM text (openvpn/ikev2)
    public String clientCertificate;
    public String clientKey;
    public String controlWrapType; // openvpn tls_auth/tls_crypt/tls_crypt_v2
    public String controlWrapKey;
    public String preSharedKey; // ikev2
    public String localId; // ikev2
    public String remoteId; // ikev2
    public String certSha256; // TLS cert SHA-256 pin (trusttunnel/masque)
    public Boolean disableSNI; // trusttunnel/masque: handshake without SNI
    public String extraJson; // advanced: extra sing-box fields merged into the outbound/endpoint

    @Override
    public void initializeDefaultValues() {
        if (protocol == null || protocol.isEmpty()) protocol = "trusttunnel";
        if (serverPort == null) {
            if ("openvpn".equals(protocol)) serverPort = 1194;
            else if ("ikev2".equals(protocol)) serverPort = 500;
            else serverPort = 443;
        }
        if (username == null) username = "";
        if (password == null) password = "";
        if (sni == null) sni = "";
        if (insecure == null) insecure = false;
        if (quic == null) quic = false;
        if (network == null) network = "";
        if (privateKey == null) privateKey = "";
        if (publicKey == null) publicKey = "";
        if (localAddress == null) localAddress = "";
        if (mtu == null) mtu = 0;
        if (flavor == null || flavor.isEmpty()) flavor = "anyconnect";
        if (authGroup == null) authGroup = "";
        if (cookie == null) cookie = "";
        if (certificate == null) certificate = "";
        if (clientCertificate == null) clientCertificate = "";
        if (clientKey == null) clientKey = "";
        if (controlWrapType == null) controlWrapType = "";
        if (controlWrapKey == null) controlWrapKey = "";
        if (preSharedKey == null) preSharedKey = "";
        if (localId == null) localId = "";
        if (remoteId == null) remoteId = "";
        if (certSha256 == null) certSha256 = "";
        if (disableSNI == null) disableSNI = false;
        if (extraJson == null) extraJson = "";
        super.initializeDefaultValues();
    }

    @Override
    public void serialize(ByteBufferOutput output) {
        output.writeInt(3); // version
        super.serialize(output);
        output.writeString(protocol);
        output.writeString(username);
        output.writeString(password);
        output.writeString(sni);
        output.writeBoolean(insecure);
        output.writeBoolean(quic);
        output.writeString(network);
        output.writeString(privateKey);
        output.writeString(publicKey);
        output.writeString(localAddress);
        output.writeInt(mtu);
        output.writeString(flavor);
        output.writeString(authGroup);
        output.writeString(cookie);
        output.writeString(certificate);
        output.writeString(clientCertificate);
        output.writeString(clientKey);
        output.writeString(controlWrapType);
        output.writeString(controlWrapKey);
        output.writeString(preSharedKey);
        output.writeString(localId);
        output.writeString(remoteId);
        output.writeString(extraJson);
        output.writeString(certSha256);
        output.writeBoolean(disableSNI != null && disableSNI);
    }

    @Override
    public void deserialize(ByteBufferInput input) {
        int version = input.readInt();
        super.deserialize(input);
        protocol = input.readString();
        username = input.readString();
        password = input.readString();
        sni = input.readString();
        insecure = input.readBoolean();
        quic = input.readBoolean();
        network = input.readString();
        privateKey = input.readString();
        publicKey = input.readString();
        localAddress = input.readString();
        mtu = input.readInt();
        flavor = input.readString();
        authGroup = input.readString();
        cookie = input.readString();
        certificate = input.readString();
        clientCertificate = input.readString();
        clientKey = input.readString();
        controlWrapType = input.readString();
        controlWrapKey = input.readString();
        preSharedKey = input.readString();
        localId = input.readString();
        remoteId = input.readString();
        extraJson = input.readString();
        certSha256 = version >= 2 ? input.readString() : "";
        disableSNI = version >= 3 && input.readBoolean();
    }

    @NotNull
    @Override
    public LxBean clone() {
        return KryoConverters.deserialize(new LxBean(), KryoConverters.serialize(this));
    }

    public static final Creator<LxBean> CREATOR = new CREATOR<LxBean>() {
        @NonNull
        @Override
        public LxBean newInstance() {
            return new LxBean();
        }

        @Override
        public LxBean[] newArray(int size) {
            return new LxBean[size];
        }
    };
}
