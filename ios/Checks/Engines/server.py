"""A server for the checks that behaves as badly as the internet does. Usage: server.py <port> <folder>
/ok/x      the file, with ranges
/break/x   the connection ends in the middle, the first two times
/page/x    a page with an error instead of the file, the first two times
/bad/x     always a file of the right length with one wrong byte
/bad1/x    the same, only the first time
/never/x   always an error
/slow/x    a little at a time
"""
import http.server, os, sys, time, collections

count = collections.Counter()

class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def do_GET(self):
        _, how, name = self.path.split("/", 2)
        if how == "count":
            body = str(count["/" + name]).encode()
            self.send_response(200); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
            return
        count[self.path] += 1
        turn = count[self.path]
        if how == "never" or (how == "page" and turn <= 2):
            body = b"<html>Service unavailable</html>"
            self.send_response(503); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
            return
        data = open(os.path.join(sys.argv[2], os.path.basename(name)), "rb").read()
        whole = len(data)
        if how == "bad" or (how == "bad1" and turn == 1):
            data = data[:whole // 2] + bytes([data[whole // 2] ^ 255]) + data[whole // 2 + 1:]
        start = 0
        wanted = self.headers.get("Range")
        if wanted:
            start = int(wanted.split("=")[1].split("-")[0])
            self.send_response(206)
            self.send_header("Content-Range", f"bytes {start}-{whole - 1}/{whole}")
            count["/resumed/" + name] += 1
        else:
            self.send_response(200)
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("ETag", '"pinned"')
        self.send_header("Last-Modified", "Mon, 01 Sep 2025 08:32:58 GMT")
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Content-Length", str(whole - start))
        self.end_headers()
        body = data[start:]
        if how == "break" and turn <= 2:
            self.wfile.write(body[:len(body) // 2]); self.wfile.flush(); self.close_connection = True
            return
        step = 1 << 16
        try:
            for at in range(0, len(body), step):
                self.wfile.write(body[at:at + step])
                if how == "slow":
                    self.wfile.flush(); time.sleep(0.05)
        except OSError:
            pass

http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), Handler).serve_forever()
