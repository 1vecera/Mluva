"""A speech service for tests/phone_more.sh: no live words, one refusal, then a text with the number of the upload."""
import http.server, itertools, json

count = itertools.count(1)


class Service(http.server.BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def answer(self, status, value):
        body = json.dumps(value).encode()
        self.send_response(status)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        self.answer(500, {})

    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"]))
        n = next(count)
        print("upload", n, "scribe" if b"scribe_v3" in body else "another model", flush=True)
        self.answer(500 if n == 1 else 200, {"text": f"new line text {n}", "language_code": "eng"})


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Service)
print(f"http://127.0.0.1:{server.server_address[1]}", flush=True)
server.serve_forever()
