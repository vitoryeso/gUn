#!/usr/bin/env python3
"""Capture real UI screenshots into docs/screenshots/ with deterministic fixtures.

Requires Playwright (Python) and a Chrome/Edge executable. Starts the real
desktop backend locally, intercepts only the network API/thumb/audio requests
with in-memory fixtures so screenshots are reproducible without YouTube access.

Usage:
  python tools/capture_screenshots.py [--out DIR] [--chrome PATH]
"""
from __future__ import annotations

import argparse
import base64
import colorsys
import hashlib
import io
import json
import math
import os
import socket
import subprocess
import sys
import time
from functools import lru_cache
from pathlib import Path
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_OUT = ROOT / "docs" / "screenshots"

CHROME_CANDIDATES = [
    r"C:\Program Files\Google\Chrome\Application\chrome.exe",
    r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
    "/usr/bin/google-chrome",
    "/usr/bin/chromium",
    "/usr/bin/chromium-browser",
]

SONG_FIXTURE = [
    ("dQw4w9WgXcQ", "One More Time", "Daft Punk", "Discovery", "5:20"),
    ("kXYiU_JCYtU", "Around the World", "Daft Punk", "Homework", "7:09"),
    ("fJ9rUzIMcZQ", "Harder, Better, Faster, Stronger", "Daft Punk", "Discovery", "3:44"),
    ("L_jWHffIx5E", "Get Lucky", "Daft Punk", "Random Access Memories", "6:09"),
    ("1w7OgIMMRc4", "Digital Love", "Daft Punk", "Discovery", "4:58"),
    ("5NV6Rdv1a3I", "Instant Crush", "Daft Punk", "Random Access Memories", "5:37"),
    ("FGBhQbmPwH8", "Aerodynamic", "Daft Punk", "Discovery", "3:27"),
    ("rY0WxgSXdEE", "Veridis Quo", "Daft Punk", "Discovery", "5:45"),
    ("s5XeV3sJ8jE", "Something About Us", "Daft Punk", "Discovery", "3:51"),
    ("DbK1jF6dJc4", "Technologic", "Daft Punk", "Human After All", "4:44"),
    ("S-aqoIA8eWE", "Robot Rock", "Daft Punk", "Human After All", "4:47"),
    ("A7JfUwJ8nOQ", "Doin' It Right", "Daft Punk", "Random Access Memories", "4:11"),
]

ARTIST_FIXTURE = [
    {"kind": "artist", "id": "UC_DP", "title": "Daft Punk", "subtitle": "38,4 mi ouvintes mensais", "detail": "", "duration": "", "thumb": "https://yt3.googleusercontent.com/dp.jpg", "subtype": "Artista"},
    {"kind": "artist", "id": "UC_KM", "title": "Kavinsky", "subtitle": "4,8 mi ouvintes mensais", "detail": "", "duration": "", "thumb": "https://yt3.googleusercontent.com/km.jpg", "subtype": "Artista"},
    {"kind": "artist", "id": "UC_JF", "title": "Justice", "subtitle": "5,1 mi ouvintes mensais", "detail": "", "duration": "", "thumb": "https://yt3.googleusercontent.com/jf.jpg", "subtype": "Artista"},
]

ALBUM_FIXTURE = [
    {"kind": "album", "id": "MPRE_DISCOVERY", "title": "Discovery", "subtitle": "Daft Punk • 2001", "detail": "", "duration": "", "thumb": "https://yt3.googleusercontent.com/discovery.jpg", "subtype": "Álbum"},
    {"kind": "album", "id": "MPRE_RAM", "title": "Random Access Memories", "subtitle": "Daft Punk • 2013", "detail": "", "duration": "", "thumb": "https://yt3.googleusercontent.com/ram.jpg", "subtype": "Álbum"},
    {"kind": "album", "id": "MPRE_HOMEWORK", "title": "Homework", "subtitle": "Daft Punk • 1997", "detail": "", "duration": "", "thumb": "https://yt3.googleusercontent.com/homework.jpg", "subtype": "Álbum"},
]


def _song_items():
    return [
        {
            "kind": "song", "id": vid, "title": title,
            "subtitle": artist, "detail": album, "duration": dur,
            "thumb": "https://i.ytimg.com/vi/%s/mqdefault.jpg" % vid, "subtype": "",
        }
        for vid, title, artist, album, dur in SONG_FIXTURE
    ]


def _artist_page():
    songs = _song_items()
    albums = ALBUM_FIXTURE
    return {
        "kind": "artist",
        "id": "UC_DP",
        "title": "Daft Punk",
        "subtitle": "38,4 mi ouvintes mensais",
        "thumb": "https://yt3.googleusercontent.com/dp.jpg",
        "description": (
            "Daft Punk foi uma dupla francesa de música eletrônica formada em 1993 por Thomas Bangalter e Guy-Manuel de Homem-Christo. "
            "Revolucionou o house e o electro com discos icônicos como Homework, Discovery e Random Access Memories."
        ),
        "meta": {"monthlyListeners": "38,4 mi", "subscribers": "7,1 mi"},
        "sections": [
            {"title": "Top músicas", "kind": "songs", "items": songs},
            {"title": "Álbuns", "kind": "albums", "items": albums},
            {"title": "Singles e EPs", "kind": "albums", "items": albums[:2]},
            {"title": "Os fãs também podem gostar de...", "kind": "artists", "items": ARTIST_FIXTURE[1:]},
        ],
        "tracks": [],
    }


@lru_cache(maxsize=64)
def _cover_png(seed: str) -> bytes:
    from PIL import Image, ImageDraw

    digest = hashlib.md5(seed.encode("utf-8")).digest()
    hue = digest[0] / 255.0
    r1, g1, b1 = [int(c * 255) for c in colorsys.hsv_to_rgb(hue, 0.62, 0.62)]
    r2, g2, b2 = [int(c * 255) for c in colorsys.hsv_to_rgb((hue + 0.12) % 1, 0.78, 0.28)]
    img = Image.new("RGB", (160, 160))
    px = img.load()
    for y in range(160):
        for x in range(160):
            t = (x + y) / 318.0
            px[x, y] = (int(r1 + (r2 - r1) * t), int(g1 + (g2 - g1) * t), int(b1 + (b2 - b1) * t))
    draw = ImageDraw.Draw(img)
    cx = 40 + digest[1] % 80
    cy = 40 + digest[2] % 80
    rad = 22 + digest[3] % 26
    draw.ellipse((cx - rad, cy - rad, cx + rad, cy + rad), fill=(12, 12, 16))
    draw.ellipse((cx - 7, cy - 7, cx + 7, cy + 7), fill=(229, 45, 59))
    draw.rectangle((0, 132, 160, 160), fill=(9, 9, 12))
    out = io.BytesIO()
    img.save(out, format="PNG", optimize=True)
    return out.getvalue()


@lru_cache(maxsize=1)
def _beat_wav() -> bytes:
    try:
        import numpy as np
    except Exception:
        np = None
    rate = 12000
    seconds = 64
    n = rate * seconds
    if np is not None:
        t = np.arange(n, dtype=np.float64) / rate
        beat = 0.5  # 120 BPM
        phase = np.mod(t, beat)
        kick_env = np.exp(-phase * 26.0)
        kick = np.sin(2 * np.pi * 62.0 * t) * kick_env * 0.55
        hat_env = np.exp(-np.mod(t + 0.25, beat) * 90.0)
        rng = np.random.default_rng(7)
        hat = rng.uniform(-1.0, 1.0, n) * hat_env * 0.10
        bass = np.sin(2 * np.pi * 110.0 * t) * 0.08 * (0.6 + 0.4 * np.sin(2 * np.pi * 0.25 * t))
        pcm = np.clip((kick + hat + bass) * 32767.0, -32768, 32767).astype("<i2")
        data = pcm.tobytes()
    else:
        data = b"\x00\x00" * n
    import struct
    header = b"RIFF" + struct.pack("<I", 36 + len(data)) + b"WAVEfmt " + struct.pack(
        "<IHHIIHH", 16, 1, 1, rate, rate * 2, 2, 16
    ) + b"data" + struct.pack("<I", len(data))
    return header + data


def _wav_response(range_header: str | None):
    body = _beat_wav()
    total = len(body)
    if range_header and range_header.startswith("bytes="):
        spec = range_header.split("=", 1)[1].split(",", 1)[0]
        start_s, _, end_s = spec.partition("-")
        try:
            start = int(start_s) if start_s else 0
            end = int(end_s) if end_s else total - 1
        except ValueError:
            start, end = 0, total - 1
        end = min(end, total - 1)
        chunk = body[start : end + 1]
        return 206, {
            "Content-Type": "audio/wav",
            "Accept-Ranges": "bytes",
            "Content-Range": "bytes %d-%d/%d" % (start, end, total),
            "Content-Length": str(len(chunk)),
        }, chunk
    return 200, {
        "Content-Type": "audio/wav",
        "Accept-Ranges": "bytes",
        "Content-Length": str(total),
    }, body


def _free_port() -> int:
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def _find_chrome(explicit: str | None) -> str:
    if explicit:
        return explicit
    for candidate in CHROME_CANDIDATES:
        if os.path.isfile(candidate):
            return candidate
    raise SystemExit("Chrome/Edge não encontrado; passe --chrome PATH")


def _start_backend(port: int) -> subprocess.Popen:
    creationflags = 0
    if os.name == "nt":
        creationflags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
    proc = subprocess.Popen(
        [sys.executable, str(ROOT / "desktop" / "backend.py"), "--host", "127.0.0.1", "--port", str(port)],
        cwd=str(ROOT),
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        creationflags=creationflags,
    )
    deadline = time.time() + 15
    while time.time() < deadline:
        try:
            with socket.create_connection(("127.0.0.1", port), timeout=0.3):
                return proc
        except OSError:
            if proc.poll() is not None:
                raise SystemExit("backend.py encerrou antes de subir")
            time.sleep(0.15)
    proc.kill()
    raise SystemExit("timeout aguardando backend.py")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Capture docs/screenshots from the real UI")
    parser.add_argument("--out", default=str(DEFAULT_OUT))
    parser.add_argument("--chrome", default=None)
    args = parser.parse_args(argv)

    try:
        from playwright.sync_api import sync_playwright
    except Exception as exc:
        raise SystemExit("Playwright não instalado (%s). Instale com: python -m pip install playwright" % exc)

    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    chrome = _find_chrome(args.chrome)
    port = _free_port()
    backend = _start_backend(port)
    base_url = "http://127.0.0.1:%d/" % port
    try:
        with sync_playwright() as p:
            browser = p.chromium.launch(executable_path=chrome, headless=True, args=["--autoplay-policy=no-user-gesture-required"])
            context = browser.new_context(viewport={"width": 1600, "height": 1000}, device_scale_factor=1)
            context.add_init_script(
                """
                try {
                  localStorage.setItem('gun.lang.v1', 'pt');
                } catch (e) {}
                """
            )

            def route(r):
                url = r.request.url
                path = urlsplit(url).path
                if path == "/api/update":
                    r.fulfill(status=200, content_type="application/json", body=json.dumps({
                        "current": "1.4.0", "latest": "1.4.0",
                        "url": "https://github.com/vitoryeso/gUn/releases/latest", "behind": False,
                    }))
                elif path == "/api/system/cursor":
                    r.fulfill(status=200, content_type="application/json", body=json.dumps({"size": 32, "source": "mock"}))
                elif path.startswith("/api/account"):
                    r.fulfill(status=200, content_type="application/json", body=json.dumps({
                        "mode": "anonymous", "connected": False, "configured": False,
                        "client_id_source": "placeholder", "email": "", "name": "", "pending": False,
                        "last_error": "",
                    }))
                elif path.startswith("/api/library/"):
                    rest = path[len("/api/library/"):]
                    kind = unquote(rest.split("/", 1)[0])
                    if kind == "artists":
                        items = ARTIST_FIXTURE
                    elif kind in ("albums", "eps"):
                        items = ALBUM_FIXTURE
                    else:
                        items = _song_items()
                    r.fulfill(status=200, content_type="application/json", body=json.dumps(items))
                elif path.startswith("/api/browse/"):
                    r.fulfill(status=200, content_type="application/json", body=json.dumps(_artist_page()))
                elif path.startswith("/api/stream/"):
                    r.fulfill(status=200, content_type="application/json", body=json.dumps({
                        "url": base_url + "api/audio/mock?u=https%3A%2F%2Fexample.googlevideo.com%2Fmock",
                        "visitor": "mock", "source": "mock",
                    }))
                elif path.startswith("/api/audio/"):
                    status, headers, body = _wav_response(r.request.headers.get("range"))
                    r.fulfill(status=status, headers=headers, body=body)
                elif path == "/api/thumb" or "i.ytimg.com" in url or "googleusercontent" in url or "ggpht.com" in url:
                    r.fulfill(status=200, content_type="image/png", body=_cover_png(url))
                else:
                    r.continue_()

            context.route("**/*", route)
            page = context.new_page()
            page.goto(base_url, wait_until="networkidle")
            page.wait_for_timeout(600)

            def hide_cursor():
                page.evaluate(
                    """() => {
                      const c = document.getElementById('gun-cursor');
                      if (c) c.classList.add('hidden');
                      document.documentElement.classList.remove('gun-cursor-ready');
                    }"""
                )

            # Populate the library and load one track into each deck.
            page.fill("#q", "Daft Punk")
            page.press("#q", "Enter")
            page.wait_for_selector("#results .result", timeout=8000)
            page.wait_for_timeout(500)
            load_a = page.locator("#results .result .load-btn.a").first
            load_b = page.locator("#results .result .load-btn.b").nth(1)
            load_a.click()
            load_b.click()
            page.wait_for_timeout(2500)
            # Queue a few tracks so A SEGUIR has content available.
            for i in range(3):
                add = page.locator("#results .result .queue-btn").nth(i)
                if add.count():
                    add.click()
            page.wait_for_timeout(3500)
            hide_cursor()
            page.screenshot(path=str(out_dir / "gun-controladora.png"))

            # Artist page (Explorar).
            page.click('.lib-tab[data-tab="artists"]')
            page.fill("#q", "Daft Punk")
            page.press("#q", "Enter")
            page.wait_for_selector("#results .result.card", timeout=8000)
            page.wait_for_timeout(300)
            page.locator("#results .result.card").first.click()
            page.wait_for_selector("#browse-view .browse-head .browse-title", timeout=8000)
            page.wait_for_timeout(3500)
            hide_cursor()
            page.screenshot(path=str(out_dir / "gun-explorar.png"))

            # Back to controladora: PFL B + SPLIT active, close-up on MASTER OUTPUT + EQ/SAÍDAS.
            page.click("#nav-controls")
            page.wait_for_timeout(400)
            for selector in ("#pfl-B", "#split-cue"):
                el = page.locator(selector)
                if el.count():
                    el.click()
            delay = page.locator("#cue-delay")
            if delay.count():
                delay.evaluate("el => { el.value = '2'; el.dispatchEvent(new Event('input', {bubbles: true})); }")
            page.wait_for_timeout(3500)
            hide_cursor()
            boxes = []
            for selector in ("#output-rack", "#eq-rack"):
                el = page.locator(selector)
                if el.count():
                    box = el.bounding_box()
                    if box:
                        boxes.append(box)
            if boxes:
                x0 = max(0, min(b["x"] for b in boxes) - 14)
                y0 = max(0, min(b["y"] for b in boxes) - 14)
                x1 = max(b["x"] + b["width"] for b in boxes) + 14
                y1 = max(b["y"] + b["height"] for b in boxes) + 14
                page.screenshot(
                    path=str(out_dir / "gun-saidas-eq.png"),
                    clip={"x": x0, "y": y0, "width": x1 - x0, "height": y1 - y0},
                )
            else:
                page.screenshot(path=str(out_dir / "gun-saidas-eq.png"))

            browser.close()
    finally:
        backend.terminate()
        try:
            backend.wait(timeout=5)
        except subprocess.TimeoutExpired:
            backend.kill()

    print("Screenshots em %s" % out_dir)
    for name in ("gun-controladora.png", "gun-explorar.png", "gun-saidas-eq.png"):
        path = out_dir / name
        print("  %s (%d bytes)" % (path, path.stat().st_size if path.exists() else 0))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
