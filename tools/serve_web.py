#!/usr/bin/env python3
"""Serve build/web/ locally with the MIME types Godot's Web export needs."""

from __future__ import annotations

import argparse
import functools
import http.server
import socket
import sys
import webbrowser
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WEB_DIR = ROOT / "build" / "web"


class WebHandler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".wasm": "application/wasm",
        ".pck": "application/octet-stream",
        ".js": "text/javascript; charset=utf-8",
        ".html": "text/html; charset=utf-8",
        ".json": "application/json; charset=utf-8",
    }

    def end_headers(self) -> None:
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def log_message(self, format: str, *args: object) -> None:
        sys.stderr.write("[web] %s - %s\n" % (self.address_string(), format % args))


def serve(host: str, port: int, directory: Path = WEB_DIR, open_browser: bool = False) -> None:
    if not (directory / "index.html").is_file():
        raise SystemExit(
            f"No Web build at {directory}. Run `python tools/build_web.py` first."
        )
    handler = functools.partial(WebHandler, directory=str(directory))
    with http.server.ThreadingHTTPServer((host, port), handler) as httpd:
        shown_host = "127.0.0.1" if host in ("0.0.0.0", "::") else host
        url = f"http://{shown_host}:{port}/"
        print(f"Serving {directory} at {url}")
        if host == "0.0.0.0":
            try:
                lan_ip = socket.gethostbyname(socket.gethostname())
                print(f"LAN: http://{lan_ip}:{port}/")
            except OSError:
                pass
        print("Press Ctrl+C to stop.")
        if open_browser:
            webbrowser.open(url)
        try:
            httpd.serve_forever()
        except KeyboardInterrupt:
            print()


def main() -> int:
    parser = argparse.ArgumentParser(description="Serve build/web/ locally.")
    parser.add_argument("--host", default="127.0.0.1", help="Bind address (default: 127.0.0.1; use 0.0.0.0 for LAN/mobile).")
    parser.add_argument("--port", type=int, default=8080, help="Port (default: 8080).")
    parser.add_argument("--dir", default=str(WEB_DIR), help="Directory to serve (default: build/web).")
    parser.add_argument("--open", action="store_true", help="Open the preview in the default browser.")
    args = parser.parse_args()
    serve(args.host, args.port, Path(args.dir).resolve(), open_browser=args.open)
    return 0


if __name__ == "__main__":
    sys.exit(main())
