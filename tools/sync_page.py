#!/usr/bin/env python3
"""Verify that Ship's Page.html matches desktop/web/index.html.

The canonical UI lives in apps/gUn/g-un.sexp (Page.html). The desktop build
embeds desktop/web/index.html. This check starts the Ship app with `ship exec
apps/gUn@live`, fetches GET / on 127.0.0.1:8787 and compares the HTML.

If `ship` is not installed (e.g. on CI runners), the check is skipped with a
clear warning and exit code 0. Pass --require-ship to make a missing ship fail.
"""
from __future__ import annotations

import argparse
import difflib
import os
import shutil
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
INDEX = ROOT / "desktop" / "web" / "index.html"
PORT = 8787
URL = "http://127.0.0.1:%d/" % PORT


def _normalize(text: str) -> str:
    return text.replace("\r\n", "\n").replace("\r", "\n")


def _port_open(host: str = "127.0.0.1", port: int = PORT) -> bool:
    try:
        with socket.create_connection((host, port), timeout=0.3):
            return True
    except OSError:
        return False


def _fetch(url: str) -> str:
    with urllib.request.urlopen(url, timeout=5) as resp:
        return resp.read().decode("utf-8")


def _terminate(proc: subprocess.Popen) -> None:
    if proc.poll() is not None:
        return
    try:
        if os.name == "nt":
            proc.terminate()
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                proc.kill()
        else:
            proc.terminate()
            try:
                proc.wait(timeout=5)
            except subprocess.TimeoutExpired:
                proc.kill()
    except OSError:
        pass


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Check Ship Page.html vs desktop/web/index.html")
    parser.add_argument("--timeout", type=float, default=120.0, help="seconds to wait for ship exec")
    parser.add_argument("--require-ship", action="store_true", help="fail when ship is not installed")
    args = parser.parse_args(argv)

    ship = shutil.which("ship")
    if not ship:
        msg = "aviso: `ship` não encontrado no PATH; pulando verificação Page.html == desktop/web/index.html."
        if args.require_ship:
            print(msg, file=sys.stderr)
            return 2
        print(msg)
        return 0

    if not (ROOT / "apps" / "gUn" / "g-un.sexp").is_file():
        print("erro: apps/gUn/g-un.sexp não encontrado em %s" % ROOT, file=sys.stderr)
        return 2
    if not INDEX.is_file():
        print("erro: desktop/web/index.html não encontrado", file=sys.stderr)
        return 2

    if _port_open():
        print("erro: porta 8787 já está em uso; feche o gUn/ship exec antes de rodar o check.", file=sys.stderr)
        return 2

    creationflags = 0
    if os.name == "nt":
        creationflags = getattr(subprocess, "CREATE_NEW_PROCESS_GROUP", 0)
    proc = subprocess.Popen(
        [ship, "exec", "apps/gUn@live"],
        cwd=str(ROOT),
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        encoding="utf-8",
        errors="replace",
        creationflags=creationflags,
    )
    try:
        deadline = time.time() + args.timeout
        html = None
        while time.time() < deadline:
            if proc.poll() is not None:
                out = proc.stdout.read() if proc.stdout else ""
                print("erro: `ship exec apps/gUn@live` terminou antes de servir HTTP:\n%s" % out, file=sys.stderr)
                return 2
            if _port_open():
                try:
                    html = _fetch(URL)
                    break
                except (urllib.error.URLError, OSError):
                    pass
            time.sleep(0.25)
        if html is None:
            print("erro: timeout aguardando ship exec servir %s" % URL, file=sys.stderr)
            return 2
    finally:
        _terminate(proc)
        if proc.stdout:
            try:
                proc.stdout.close()
            except OSError:
                pass

    expected = INDEX.read_text(encoding="utf-8")
    if _normalize(html) == _normalize(expected):
        print("OK: Page.html == desktop/web/index.html (%d bytes)" % len(html.encode("utf-8")))
        return 0

    diff = list(
        difflib.unified_diff(
            _normalize(expected).splitlines(),
            _normalize(html).splitlines(),
            fromfile="desktop/web/index.html",
            tofile="apps/gUn Page.html",
            lineterm="",
        )
    )
    print("Divergência entre desktop/web/index.html e Page.html (%d linhas de diff):" % len(diff))
    for line in diff[:80]:
        print(line)
    if len(diff) > 80:
        print("... (%d linhas omitidas)" % (len(diff) - 80))
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
