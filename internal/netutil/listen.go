// Package netutil provides shared network listener helpers.
package netutil

import (
	"fmt"
	"net"
	"os"
	"strings"
)

// UnixPrefix marks a listen address as a Unix domain socket path rather than a
// TCP "host:port" address. For example, "unix:/run/iron-proxy/http.sock".
const UnixPrefix = "unix:"

// IsUnix reports whether addr targets a Unix domain socket.
func IsUnix(addr string) bool {
	return strings.HasPrefix(addr, UnixPrefix)
}

// Listen creates a net.Listener for addr. When addr carries a "unix:" prefix it
// binds a Unix domain socket at the given filesystem path; otherwise addr is
// treated as a TCP "host:port" address (including ":0" for an OS-assigned port).
//
// For Unix sockets a stale socket file left behind by a previous unclean
// shutdown is removed first, but only when it is actually a socket — a regular
// file at that path is never clobbered. The returned *net.UnixListener unlinks
// the socket on Close, so a clean shutdown leaves nothing behind.
func Listen(addr string) (net.Listener, error) {
	if path, ok := strings.CutPrefix(addr, UnixPrefix); ok {
		return listenUnix(path)
	}
	return net.Listen("tcp", addr)
}

func listenUnix(path string) (net.Listener, error) {
	if path == "" {
		return nil, fmt.Errorf("unix socket path is empty")
	}
	if fi, err := os.Stat(path); err == nil {
		if fi.Mode()&os.ModeSocket == 0 {
			return nil, fmt.Errorf("refusing to remove %q: not a unix socket", path)
		}
		if err := os.Remove(path); err != nil {
			return nil, fmt.Errorf("removing stale unix socket %q: %w", path, err)
		}
	}
	return net.Listen("unix", path)
}
