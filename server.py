"""Logs "<path> <user agent>" for every request, so a test can tell which browser asked."""
import http.server
import socketserver
import sys

log = open(sys.argv[1], "a", buffering=1)


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        log.write(f"{self.path} {self.headers.get('User-Agent', '-')}\n")
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.end_headers()
        self.wfile.write(b"<title>ok</title>ok")

    def log_message(self, *args):
        pass


# Not http.server.HTTPServer: that one looks up the machine's name, and macOS
# then asks whether Python may find devices on the local network.
class Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True


Server(("127.0.0.1", 8765), Handler).serve_forever()
