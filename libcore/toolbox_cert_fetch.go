package libcore

import (
	"context"
	"crypto/sha256"
	"crypto/tls"
	"encoding/hex"
	"fmt"
	"net"
	"strconv"
	"strings"
	"time"

	"github.com/sagernet/quic-go"
)

// FetchCertSha256 connects to address:port (TCP TLS, or QUIC when useQuic)
// with the given SNI, accepts any certificate, and returns the leaf
// certificate SHA-256 fingerprint as lowercase hex. On failure it returns
// a string starting with "ERROR:".
func FetchCertSha256(address string, port int32, serverName string, useQuic bool) string {
	address = strings.TrimSpace(address)
	serverName = strings.TrimSpace(serverName)
	if address == "" || port <= 0 || port > 65535 {
		return "ERROR: address/port empty"
	}
	if serverName == "" {
		serverName = address
	}
	tlsConf := &tls.Config{
		InsecureSkipVerify: true, //nolint:gosec // fingerprint fetch only
		ServerName:         serverName,
		NextProtos:         []string{"h3", "h2", "http/1.1"},
	}
	target := net.JoinHostPort(address, strconv.Itoa(int(port)))
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	var raw []byte
	if useQuic {
		conn, err := quic.DialAddr(ctx, target, tlsConf, &quic.Config{HandshakeIdleTimeout: 8 * time.Second})
		if err != nil {
			return "ERROR: " + err.Error()
		}
		defer conn.CloseWithError(0, "")
		certs := conn.ConnectionState().TLS.PeerCertificates
		if len(certs) == 0 {
			return "ERROR: no peer certificate"
		}
		raw = certs[0].Raw
	} else {
		dialer := &tls.Dialer{Config: tlsConf, NetDialer: &net.Dialer{Timeout: 8 * time.Second}}
		conn, err := dialer.DialContext(ctx, "tcp", target)
		if err != nil {
			return "ERROR: " + err.Error()
		}
		defer conn.Close()
		certs := conn.(*tls.Conn).ConnectionState().PeerCertificates
		if len(certs) == 0 {
			return "ERROR: no peer certificate"
		}
		raw = certs[0].Raw
	}
	sum := sha256.Sum256(raw)
	return fmt.Sprintf("%s", hex.EncodeToString(sum[:]))
}
