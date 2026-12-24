package libcore

import (
	"context"
	"crypto/sha256"
	"crypto/tls"
	"encoding/base64"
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
	return fetchCertSha256(address, port, serverName, useQuic, false)
}

// FetchCertChainSha256 is like FetchCertSha256 but returns the Juicity
// pinned_certchain_sha256 (hash of the whole certificate chain, base64).
func FetchCertChainSha256(address string, port int32, serverName string, useQuic bool) string {
	return fetchCertSha256(address, port, serverName, useQuic, true)
}

func fetchCertSha256(address string, port int32, serverName string, useQuic bool, chainHash bool) string {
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
	var raws [][]byte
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
		for _, c := range certs {
			raws = append(raws, c.Raw)
		}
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
		for _, c := range certs {
			raws = append(raws, c.Raw)
		}
	}
	if chainHash {
		// Juicity/V2Ray pinned certchain hash: iterative
		// sha256(prev || sha256(cert)) over the whole chain, base64.
		var chain []byte
		for _, raw := range raws {
			certHash := sha256.Sum256(raw)
			if chain == nil {
				chain = certHash[:]
			} else {
				next := sha256.Sum256(append(chain, certHash[:]...))
				chain = next[:]
			}
		}
		return base64.StdEncoding.EncodeToString(chain)
	}
	sum := sha256.Sum256(raws[0])
	return fmt.Sprintf("%s", hex.EncodeToString(sum[:]))
}
