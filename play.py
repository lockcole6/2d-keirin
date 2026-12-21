"""Run the exported game on this computer only, using Python 3."""
from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler
from pathlib import Path
from urllib.parse import urlsplit
import sys
import webbrowser

WEB = Path(__file__).resolve().parent / "build" / "web"
FILES = {"/" + f.name for f in WEB.glob("index.*") if f.is_file()}


class Game(SimpleHTTPRequestHandler):
    extensions_map = {**SimpleHTTPRequestHandler.extensions_map,
                      ".js": "text/javascript", ".wasm": "application/wasm"}

    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(WEB), **kwargs)

    def send_head(self):
        if urlsplit(self.path).path not in FILES | {"/"}:
            self.send_error(404)
            return None
        return super().send_head()

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()


if __name__ == "__main__":
    if "/index.html" not in FILES:
        raise SystemExit("Export the Web preset first.")
    preview = "--preview" in sys.argv
    with ThreadingHTTPServer(("127.0.0.1", 18747 if preview else 0), Game) as server:
        url = f"http://127.0.0.1:{server.server_port}/"
        print("2DKeirin", url, flush=True)
        if not preview:
            webbrowser.open(url)
        try:
            if preview:
                # End the background preview after two hours without requests.
                import time
                server.timeout = 7200
                while True:
                    started = time.monotonic()
                    server.handle_request()
                    if time.monotonic() - started >= server.timeout:
                        break
            else:
                server.serve_forever()
        except KeyboardInterrupt:
            pass
