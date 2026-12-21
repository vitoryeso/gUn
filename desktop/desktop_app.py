"""gUn desktop launcher (Windows first, cross-platform where pywebview works).

Starts the Python backend on a local random port and opens it in a native
WebView2 window (via pywebview). Use `--no-window` for a plain browser dev
server, or `--port 8787` for a fixed port. `--lan` binds to 0.0.0.0 and
protects the API with a token (`?t=...` or the `gun_lan` cookie).
"""
from __future__ import annotations

import argparse
import os
import secrets
import sys
import threading
from pathlib import Path

from backend import lan_urls, make_server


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
    parser.add_argument(
        "--lan",
        action="store_true",
        help="bind to 0.0.0.0 and require a token (?t= or cookie) for HTTP/API access",
    )
    parser.add_argument(
        "--token",
        default="",
        help="LAN token (default: GUN_LAN_TOKEN env or a random token printed at startup)",
    )
    args = parser.parse_args(argv)

    if args.debug:
        os.environ["GUN_DEBUG"] = "1"

    host = "0.0.0.0" if args.lan else "127.0.0.1"
    token = ""
    if args.lan:
        token = (args.token or os.environ.get("GUN_LAN_TOKEN", "")).strip()
        if not token:
            token = secrets.token_urlsafe(24)

    httpd = make_server(host, args.port, lan_token=token or None)
    bound_host, port = httpd.server_address[:2]
    url = "http://127.0.0.1:%d/" % port
    if token:
        url += "?t=" + token
    thread = threading.Thread(target=httpd.serve_forever, name="gun-http", daemon=True)
    thread.start()
    if token:
        print("gUn desktop backend (LAN): %s" % url, flush=True)
        print("  Token: %s" % token, flush=True)
        for lan_url in lan_urls(port):
            print("  LAN:   %s?t=%s" % (lan_url, token), flush=True)
        print(
            "  Avise: escuta em 0.0.0.0:%d; libere a porta no firewall só na rede confiável e use ?t=<token>." % port,
            flush=True,
        )
    else:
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
        min_size=(280, 260),
        background_color="#07090f",
    )
    icon_path = _base_dir() / "web" / "favicon.ico"
    try:
        webview.start(
            debug=args.debug,
            gui="edgechromium" if sys.platform == "win32" else None,
            private_mode=False,
            storage_path=_storage_dir(),
            icon=str(icon_path) if icon_path.is_file() else None,
        )
    finally:
        httpd.shutdown()
        httpd.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
