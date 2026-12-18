"""gUn desktop launcher (Windows first, cross-platform where pywebview works).

Starts the Python backend on a local random port and opens it in a native
WebView2 window (via pywebview). Use `--no-window` for a plain browser dev
server, or `--port 8787` for a fixed port.
"""
from __future__ import annotations

import argparse
import os
import sys
import threading
from pathlib import Path

from backend import make_server


def _base_dir():
    bundle = getattr(sys, "_MEIPASS", None)
    if bundle:
        return Path(bundle)
    return Path(__file__).resolve().parent


def _storage_dir():
    base = os.environ.get("LOCALAPPDATA") or str(Path.home() / ".local" / "share")
    path = Path(base) / "gUn" / "webview"
    path.mkdir(parents=True, exist_ok=True)
    return str(path)


def main(argv=None):
    parser = argparse.ArgumentParser(description="gUn desktop app")
    parser.add_argument("--port", type=int, default=0, help="fixed backend port (default: random free port)")
    parser.add_argument("--no-window", action="store_true", help="run only the local HTTP server (browser dev mode)")
    parser.add_argument("--debug", action="store_true", help="enable debug logs and WebView devtools")
    args = parser.parse_args(argv)

    if args.debug:
        os.environ["GUN_DEBUG"] = "1"

    httpd = make_server("127.0.0.1", args.port)
    host, port = httpd.server_address[:2]
    url = "http://%s:%d/" % (host, port)
    thread = threading.Thread(target=httpd.serve_forever, name="gun-http", daemon=True)
    thread.start()
    print("gUn desktop backend: %s" % url, flush=True)

    if args.no_window:
        try:
            thread.join()
        except KeyboardInterrupt:
            pass
        finally:
            httpd.shutdown()
            httpd.server_close()
        return 0

    import webview

    window = webview.create_window(
        "gUn — DJ Console",
        url,
        width=1600,
        height=1000,
        min_size=(1100, 720),
        background_color="#07090f",
    )
    try:
        webview.start(
            debug=args.debug,
            gui="edgechromium" if sys.platform == "win32" else None,
            private_mode=False,
            storage_path=_storage_dir(),
        )
    finally:
        httpd.shutdown()
        httpd.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
