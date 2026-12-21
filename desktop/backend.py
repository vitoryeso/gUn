"""Windows/desktop backend for gUn.

Python port of the Ship backend (apps/gUn/g-un.sexp): YouTube Music search,
library/browse metadata, direct audio stream resolution and same-origin media
proxies. Uses only requests + yt-dlp at runtime.
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import re
import shutil
import socket
import sys
import secrets
import tempfile
import threading
import time
import traceback
import unicodedata
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, unquote, urlencode, urlsplit

import requests

MUSIC_ORIGIN = "https://music.youtube.com"
SEARCH_URL = MUSIC_ORIGIN + "/youtubei/v1/search?prettyPrint=false"
BROWSE_URL = MUSIC_ORIGIN + "/youtubei/v1/browse?prettyPrint=false"
PLAYER_URL = MUSIC_ORIGIN + "/youtubei/v1/player?prettyPrint=false"
HOME_URL = MUSIC_ORIGIN + "/"

SEARCH_CLIENT_VERSION_FALLBACK = "1.20241125.01.00"
VISIONOS_CLIENT_VERSION_FALLBACK = "1.02"
INNERTUBE_VERSION_TTL = 6 * 60 * 60
INNERTUBE_DISCOVERY_URLS = (MUSIC_ORIGIN + "/", "https://www.youtube.com/")

SEARCH_CLIENT = {
    "clientName": "WEB_REMIX",
    "clientVersion": SEARCH_CLIENT_VERSION_FALLBACK,
    "hl": "pt-BR",
    "gl": "BR",
}
SEARCH_CONTEXT = {"client": SEARCH_CLIENT}

_innertube_version_lock = threading.Lock()
_innertube_version_cache = {"web": "", "visionos": "", "ts": 0.0, "source": ""}


def _innertube_cache_path():
    return os.path.join(_oauth_data_dir(), "innertube_client.json")


def _read_innertube_cache_file():
    try:
        with open(_innertube_cache_path(), "r", encoding="utf-8") as f:
            data = json.load(f)
        if isinstance(data, dict):
            return data
    except (OSError, ValueError, TypeError):
        pass
    return {}


def _write_innertube_cache_file(web_version, source):
    path = _innertube_cache_path()
    try:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        tmp = path + ".tmp"
        with open(tmp, "w", encoding="utf-8", newline="\n") as f:
            json.dump({"web_version": web_version, "source": source, "ts": time.time()}, f, ensure_ascii=False, indent=2)
        os.replace(tmp, path)
    except OSError:
        pass


def _extract_ytcfg_version(html):
    if not html:
        return ""
    for pattern in (
        r'"INNERTUBE_CLIENT_VERSION"\s*:\s*"([^"]+)"',
        r'INNERTUBE_CLIENT_VERSION\\?"\s*:\s*\\?"([^"\\]+)',
        r'"INNERTUBE_CONTEXT_CLIENT_VERSION"\s*:\s*"([^"]+)"',
    ):
        m = re.search(pattern, html)
        if m and m.group(1):
            return m.group(1)
    return ""


def _discover_web_client_version():
    """Discover the current WEB_REMIX clientVersion from music.youtube.com ytcfg.

    Env GUN_INNERTUBE_CLIENT_VERSION wins. Otherwise cache for INNERTUBE_VERSION_TTL
    (memory + file), falling back to a stale cached value or the compile-time constant.
    """
    env = os.environ.get("GUN_INNERTUBE_CLIENT_VERSION", "").strip()
    if env:
        return env
    now = time.time()
    cache_file = _read_innertube_cache_file()
    file_version = str(cache_file.get("web_version") or "")
    if file_version and not file_version.startswith("1."):
        file_version = ""
    file_ts = 0.0
    try:
        file_ts = float(cache_file.get("ts") or 0)
    except (TypeError, ValueError):
        file_ts = 0.0
    with _innertube_version_lock:
        cached = _innertube_version_cache.get("web") or file_version
        if cached and not cached.startswith("1."):
            cached = ""
        ts = max(float(_innertube_version_cache.get("ts") or 0), file_ts)
        if cached and now - ts < INNERTUBE_VERSION_TTL:
            _innertube_version_cache["web"] = cached
            return cached
        previous = cached or SEARCH_CLIENT_VERSION_FALLBACK
        discovered = ""
        for url in INNERTUBE_DISCOVERY_URLS:
            try:
                resp = requests.get(
                    url,
                    headers={"user-agent": UA_CHROME, "accept-language": "pt-BR,pt;q=0.9"},
                    timeout=10,
                )
                if resp.status_code == 200:
                    candidate = _extract_ytcfg_version(resp.text)
                    if candidate.startswith("1."):
                        discovered = candidate
                        break
            except requests.RequestException:
                continue
        if discovered:
            if discovered != previous:
                sys.stderr.write(
                    "[gUn] InnerTube clientVersion mudou: %s -> %s (ytcfg)\n" % (previous, discovered)
                )
                sys.stderr.flush()
            _innertube_version_cache.update({"web": discovered, "ts": now, "source": "ytcfg"})
            _write_innertube_cache_file(discovered, "ytcfg")
            return discovered
        fallback = cached or SEARCH_CLIENT_VERSION_FALLBACK
        _innertube_version_cache.update({"web": fallback, "ts": now, "source": "fallback"})
        return fallback


def web_client_version():
    env = os.environ.get("GUN_INNERTUBE_CLIENT_VERSION", "").strip()
    if env:
        with _innertube_version_lock:
            previous = _innertube_version_cache.get("web") or ""
            if previous and previous != env:
                sys.stderr.write("[gUn] InnerTube clientVersion mudou: %s -> %s (env)\n" % (previous, env))
                sys.stderr.flush()
            _innertube_version_cache["web"] = env
            _innertube_version_cache["source"] = "env"
        return env
    return _discover_web_client_version()


def visionos_client_version():
    env = os.environ.get("GUN_INNERTUBE_VISIONOS_VERSION", "").strip()
    if env:
        return env
    env = os.environ.get("GUN_INNERTUBE_CLIENT_VERSION", "").strip()
    if env:
        return env
    return VISIONOS_CLIENT_VERSION_FALLBACK


def search_context():
    client = dict(SEARCH_CLIENT)
    client["clientVersion"] = web_client_version()
    return {"client": client}

UA_DESKTOP = "Mozilla/5.0"
UA_CHROME = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
)
UA_SAFARI = (
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 "
    "(KHTML, like Gecko) Version/26.0 Safari/605.1.15"
)

FILTER_PARAMS = {
    "artists": "EgWKAQIgAWoMEA4QChADEAQQCRAF",
    "albums": "EgWKAQIYAWoMEA4QChADEAQQCRAF",
    "eps": "EgWKAQIYAWoMEA4QChADEAQQCRAF",
    "playlists": "EgWKAQIoAWoMEA4QChADEAQQCRAF",
}
DEFAULT_FILTER_PARAMS = "EgWKAQIIAWoMEA4QChADEAQQCRAF"

HTTP_TIMEOUT = 25
PROXY_TIMEOUT = 30
MAX_AUDIO_CHUNK = 1024 * 1024

GITHUB_REPO = "vitoryeso/gUn"
UPDATE_MANIFEST_URL = "https://github.com/%s/releases/latest/download/latest.json" % GITHUB_REPO
UPDATE_API_URL = "https://api.github.com/repos/%s/releases/latest" % GITHUB_REPO
UPDATE_RELEASES_URL = "https://github.com/%s/releases/latest" % GITHUB_REPO
UPDATE_CACHE_TTL = 6 * 60 * 60
UPDATE_FETCH_TIMEOUT = 4
_SEMVER_RE = re.compile(r"^v?(\d+)\.(\d+)\.(\d+)(?:[-+].*)?$")
_SHA256_RE = re.compile(r"^[0-9a-f]{64}$")
_update_lock = threading.Lock()
_update_memory = {}


def parse_semver(version):
    match = _SEMVER_RE.match(str(version or "").strip())
    if not match:
        return None
    return tuple(int(part) for part in match.groups())


def version_is_newer(latest, current):
    latest_tuple = parse_semver(latest)
    current_tuple = parse_semver(current)
    return bool(latest_tuple and current_tuple and latest_tuple > current_tuple)


def current_version():
    env_version = os.environ.get("GUN_VERSION", "").strip()
    if parse_semver(env_version):
        return env_version.lstrip("vV")
    candidates = []
    bundle = getattr(sys, "_MEIPASS", None)
    if bundle:
        candidates.append(Path(bundle) / "VERSION")
    here = Path(__file__).resolve().parent
    candidates.extend([here / "VERSION", here.parent / "VERSION"])
    for path in candidates:
        try:
            raw = path.read_text(encoding="utf-8").strip()
        except OSError:
            continue
        if parse_semver(raw):
            return raw.lstrip("vV")
    return "0.0.0"


def update_cache_path():
    override = os.environ.get("GUN_UPDATE_CACHE", "").strip()
    if override:
        return Path(override)
    if os.name == "nt":
        base = os.environ.get("LOCALAPPDATA") or str(Path.home() / "AppData" / "Local")
    else:
        base = os.environ.get("XDG_CACHE_HOME") or str(Path.home() / ".cache")
    return Path(base) / "gUn" / "update_cache.json"


def _normalize_update_assets(raw):
    if isinstance(raw, dict):
        items = []
        for name, item in raw.items():
            if isinstance(item, dict):
                item = dict(item)
                item.setdefault("name", name)
                items.append(item)
    elif isinstance(raw, list):
        items = raw
    else:
        return []
    assets = []
    for item in items:
        if not isinstance(item, dict):
            continue
        name = str(item.get("name") or "").strip()
        url = str(item.get("url") or "").strip()
        sha = str(item.get("sha256") or "").strip().lower()
        size = item.get("size")
        if not name or "/" in name or "\\" in name or ".." in name:
            continue
        if not url.startswith("https://") or not _SHA256_RE.match(sha):
            continue
        if not isinstance(size, int) or isinstance(size, bool) or size < 0:
            continue
        asset = {"name": name, "url": url, "size": size, "sha256": sha}
        platform = str(item.get("platform") or "").strip().lower()
        kind = str(item.get("kind") or "").strip().lower()
        if platform:
            asset["platform"] = platform
        if kind:
            asset["kind"] = kind
        assets.append(asset)
    assets.sort(key=lambda item: item["name"])
    return assets


def _normalize_update_manifest(data):
    if not isinstance(data, dict):
        return None
    latest = str(data.get("version") or data.get("latest") or data.get("tag") or data.get("tag_name") or "").strip().lstrip("vV")
    if not parse_semver(latest):
        return None
    url = str(data.get("release_url") or data.get("url") or data.get("html_url") or "").strip()
    if not url.startswith("https://"):
        url = UPDATE_RELEASES_URL
    return {"latest": latest, "url": url, "assets": _normalize_update_assets(data.get("assets"))}


def _read_update_cache(path):
    try:
        data = json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError, TypeError):
        return None
    if not isinstance(data, dict) or not isinstance(data.get("fetched_at"), (int, float)):
        return None
    normalized = _normalize_update_manifest(data)
    if normalized is None:
        return None
    return {"fetched_at": float(data["fetched_at"]), **normalized}


def _write_update_cache(path, data):
    try:
        path = Path(path)
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_name(path.name + ".tmp")
        tmp.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
        os.replace(tmp, path)
    except OSError:
        pass


def _fetch_latest_manifest():
    try:
        resp = requests.get(
            UPDATE_MANIFEST_URL,
            headers={"Accept": "application/json", "User-Agent": "gUn/" + current_version()},
            timeout=UPDATE_FETCH_TIMEOUT,
        )
    except requests.RequestException:
        return None
    if resp.status_code != 200:
        return None
    try:
        data = resp.json()
    except ValueError:
        return None
    return _normalize_update_manifest(data)


def _fetch_latest_release():
    try:
        resp = requests.get(
            UPDATE_API_URL,
            headers={"Accept": "application/vnd.github+json", "User-Agent": "gUn/" + current_version()},
            timeout=UPDATE_FETCH_TIMEOUT,
        )
    except requests.RequestException:
        return None
    if resp.status_code != 200:
        return None
    try:
        data = resp.json()
    except ValueError:
        return None
    return _normalize_update_manifest(data) if isinstance(data, dict) else None


def _fetch_latest_update():
    manifest = _fetch_latest_manifest()
    if manifest is not None:
        return manifest
    return _fetch_latest_release()


def check_for_update(fetcher=None, cache_path=None, now=None):
    current = current_version()
    result = {"current": current, "latest": current, "url": UPDATE_RELEASES_URL, "behind": False, "assets": []}
    if os.environ.get("GUN_UPDATE_CHECK", "").strip() == "0":
        return result
    cache_file = Path(cache_path) if cache_path is not None else update_cache_path()
    now = time.time() if now is None else float(now)
    key = str(cache_file)
    cached = None
    with _update_lock:
        mem = _update_memory.get(key)
        if mem and 0 <= now - mem["fetched_at"] < UPDATE_CACHE_TTL:
            cached = mem
    if cached is None:
        disk = _read_update_cache(cache_file)
        if disk and 0 <= now - disk["fetched_at"] < UPDATE_CACHE_TTL:
            cached = disk
            with _update_lock:
                _update_memory[key] = disk
    if cached is None:
        fetch = fetcher or _fetch_latest_update
        try:
            fresh = fetch()
        except Exception:
            fresh = None
        normalized = _normalize_update_manifest(fresh) if isinstance(fresh, dict) else None
        if normalized is not None:
            cached = {"fetched_at": now, **normalized}
            with _update_lock:
                _update_memory[key] = cached
            _write_update_cache(cache_file, cached)
        else:
            cached = _read_update_cache(cache_file)
    if cached:
        result["latest"] = cached["latest"]
        result["url"] = cached["url"]
        result["assets"] = cached.get("assets", [])
        result["behind"] = version_is_newer(cached["latest"], current)
    return result


def lan_urls(port):
    ips = set()
    try:
        for info in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET):
            ip = info[4][0]
            if ip and not ip.startswith("127."):
                ips.add(ip)
    except OSError:
        pass
    return ["http://%s:%d/" % (ip, port) for ip in sorted(ips)]


def system_cursor_size():
    size = 32
    source = "default"
    if sys.platform == "win32":
        try:
            import winreg
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, r"Control Panel\Cursors") as key:
                value, _ = winreg.QueryValueEx(key, "CursorBaseSize")
            size = max(16, min(256, int(value)))
            source = "windows"
        except (OSError, ValueError, TypeError):
            pass
    return {"size": size, "source": source}


class AudioError(Exception):
    """Audio resolution failure with a user-visible reason."""


# ---------------------------------------------------------------------------
# Generic JSON helpers (ports of Std.Wire.Value helpers in the Ship app)
# ---------------------------------------------------------------------------

def _dict(v):
    return v if isinstance(v, dict) else {}


def _list(v):
    return v if isinstance(v, list) else []


def string_field(v, key):
    if isinstance(v, dict):
        x = v.get(key)
        if isinstance(x, str):
            return x
    return None


def nested_string(v, k1, k2):
    if isinstance(v, dict):
        return string_field(v.get(k1), k2)
    return None


def dig(v, keys):
    cur = v
    for key in keys:
        if isinstance(cur, dict) and key in cur:
            cur = cur[key]
        else:
            return None
    return cur


def runs_text(node):
    if not isinstance(node, dict):
        return ""
    runs = node.get("runs")
    if not isinstance(runs, list):
        return ""
    out = []
    for run in runs:
        if isinstance(run, dict) and isinstance(run.get("text"), str):
            out.append(run["text"])
    return "".join(out)


def last_segment(s):
    parts = s.split(" • ")
    return parts[-1] if parts else s


def column_text(col):
    inner = dig(col, ["musicResponsiveListItemFlexColumnRenderer"])
    if isinstance(inner, dict):
        return runs_text(inner.get("text"))
    inner = dig(col, ["musicResponsiveListItemRenderer"])
    if isinstance(inner, dict):
        return runs_text(inner.get("text"))
    return ""


def flex_text(item, idx):
    cols = item.get("flexColumns") if isinstance(item, dict) else None
    if isinstance(cols, list) and len(cols) > idx:
        return column_text(cols[idx])
    return ""


def fixed_text(item, idx):
    cols = item.get("fixedColumns") if isinstance(item, dict) else None
    if not isinstance(cols, list) or len(cols) <= idx:
        return ""
    inner = dig(cols[idx], ["musicResponsiveListItemFixedColumnRenderer"])
    if isinstance(inner, dict):
        return runs_text(inner.get("text"))
    return ""


# ---------------------------------------------------------------------------
# YouTube Music search / library / browse
# ---------------------------------------------------------------------------

def _post_innertube(url, payload, cookie="", timeout=HTTP_TIMEOUT):
    headers = {
        "content-type": "application/json",
        "user-agent": UA_DESKTOP,
        "origin": MUSIC_ORIGIN,
        "referer": MUSIC_ORIGIN + "/",
    }
    if cookie:
        headers["cookie"] = cookie
    return requests.post(url, json=payload, headers=headers, timeout=timeout)


def _search_payload(query, params=None, continuation=None):
    payload = {"context": search_context()}
    if continuation:
        payload["continuation"] = continuation
    else:
        payload["query"] = query
        if params is not None:
            payload["params"] = params
    return payload


def search(q):
    try:
        resp = _post_innertube(SEARCH_URL, _search_payload(q))
    except requests.RequestException:
        return []
    if resp.status_code != 200:
        return []
    return parse_results(resp.text)


def parse_track(item):
    video_id = nested_string(item, "playlistItemData", "videoId")
    if video_id is None:
        return None
    cols = item.get("flexColumns") if isinstance(item, dict) else None
    if not isinstance(cols, list) or len(cols) == 0:
        return None
    title = column_text(cols[0])
    subtitle = column_text(cols[1]) if len(cols) > 1 else ""
    if subtitle.startswith("Música • ") or subtitle.startswith("Music • "):
        artist = last_segment(subtitle)
    else:
        artist = subtitle
    if title == "":
        return None
    return {"id": video_id, "title": title, "artist": artist, "subtitle": subtitle}


def contents_tracks(node):
    items = node.get("contents") if isinstance(node, dict) else None
    if not isinstance(items, list):
        return []
    out = []
    for item in items:
        inner = item.get("musicResponsiveListItemRenderer") if isinstance(item, dict) else None
        if isinstance(inner, dict):
            t = parse_track(inner)
            if t is not None:
                out.append(t)
    return out


def section_tracks(section):
    inner = section.get("itemSectionRenderer") if isinstance(section, dict) else None
    if isinstance(inner, dict):
        return contents_tracks(inner)
    inner = section.get("musicShelfRenderer") if isinstance(section, dict) else None
    if isinstance(inner, dict):
        return contents_tracks(inner)
    return []


def parse_results(raw):
    try:
        root = json.loads(raw)
    except (ValueError, TypeError):
        return []
    tabs = dig(root, ["contents", "tabbedSearchResultsRenderer", "tabs"])
    if not isinstance(tabs, list) or len(tabs) == 0:
        return []
    sections = dig(tabs[0], ["tabRenderer", "content", "sectionListRenderer", "contents"])
    if not isinstance(sections, list):
        return []
    out = []
    for section in sections:
        out.extend(section_tracks(section))
    return out[:20]


# ---- library search (songs / artists / albums / playlists) ----

def thumb_or_default(thumb, video_id):
    if thumb == "":
        return "https://i.ytimg.com/vi/" + video_id + "/mqdefault.jpg"
    return thumb


def split_parts(s):
    return s.split(" • ")


def part_or(arr, i):
    return arr[i] if len(arr) > i else ""


def drop_first(arr):
    return " • ".join(arr[1:])


def filter_params(filter_name):
    return FILTER_PARAMS.get(filter_name, DEFAULT_FILTER_PARAMS)


def first_shelf_items(root):
    tabs = dig(root, ["contents", "tabbedSearchResultsRenderer", "tabs"])
    if not isinstance(tabs, list) or len(tabs) == 0:
        return []
    sections = dig(tabs[0], ["tabRenderer", "content", "sectionListRenderer", "contents"])
    if not isinstance(sections, list):
        return []
    out = []
    for section in sections:
        if not isinstance(section, dict):
            continue
        shelf = section.get("musicShelfRenderer")
        if isinstance(shelf, dict):
            items = shelf.get("contents")
            if isinstance(items, list):
                out.extend(items)
    return out


def thumbnail_url(node):
    arr = dig(node, ["thumbnail", "musicThumbnailRenderer", "thumbnail", "thumbnails"])
    if isinstance(arr, list):
        if len(arr) == 0:
            return ""
        return string_field(arr[0], "url") or ""
    arr = dig(node, ["thumbnail", "thumbnails"])
    if isinstance(arr, list):
        if len(arr) == 0:
            return ""
        return string_field(arr[0], "url") or ""
    return ""


def parse_song_item(item):
    video_id = nested_string(item, "playlistItemData", "videoId")
    if video_id is None:
        return None
    title = flex_text(item, 0)
    ps = split_parts(flex_text(item, 1))
    if title == "":
        return None
    return {
        "kind": "song",
        "id": video_id,
        "title": title,
        "subtitle": part_or(ps, 0),
        "detail": part_or(ps, 1),
        "duration": part_or(ps, 2),
        "thumb": thumb_or_default("", video_id),
        "subtype": "",
    }


def parse_collection_item(item, filter_name):
    if filter_name == "artists":
        kind = "artist"
    elif filter_name in ("albums", "eps"):
        kind = "album"
    else:
        kind = "playlist"
    title = flex_text(item, 0)
    full = flex_text(item, 1)
    ps = split_parts(full)
    subtype = "Playlist" if kind == "playlist" else part_or(ps, 0)
    display_sub = full if kind == "playlist" else drop_first(ps)
    if title == "":
        return None
    browse_id = dig(item, ["navigationEndpoint", "browseEndpoint", "browseId"])
    if not isinstance(browse_id, str):
        return None
    return {
        "kind": kind,
        "id": browse_id,
        "title": title,
        "subtitle": display_sub,
        "detail": "",
        "duration": "",
        "thumb": thumbnail_url(item),
        "subtype": subtype,
    }


def _continuation_token(node):
    if not isinstance(node, dict):
        return ""
    conts = node.get("continuations")
    if isinstance(conts, list):
        for c in conts:
            if not isinstance(c, dict):
                continue
            for key in ("nextContinuationData", "nextRadioContinuationData"):
                tok = string_field(c.get(key), "continuation")
                if tok:
                    return tok
            tok = string_field(c.get("continuationCommand"), "token")
            if tok:
                return tok
            tok = string_field(c, "continuation")
            if tok:
                return tok
    tok = string_field(node.get("continuationCommand"), "token")
    if tok:
        return tok
    return ""


def _shelf_raw_items(sections):
    out = []
    token = ""
    for section in sections or []:
        if not isinstance(section, dict):
            continue
        shelf = section.get("musicShelfRenderer")
        if isinstance(shelf, dict):
            for item in _shelf_items(shelf):
                out.append(item)
            if not token:
                token = _continuation_token(shelf)
    return out, token


def _search_raw_page(root):
    tabs = dig(root, ["contents", "tabbedSearchResultsRenderer", "tabs"])
    if not isinstance(tabs, list) or len(tabs) == 0:
        return [], ""
    sections = dig(tabs[0], ["tabRenderer", "content", "sectionListRenderer", "contents"])
    return _shelf_raw_items(sections if isinstance(sections, list) else [])


def _search_continuation_raw(root):
    cc = _dict(root.get("continuationContents"))
    raw = []
    token = ""
    for key in ("musicShelfContinuation", "musicPlaylistShelfContinuation"):
        cont = cc.get(key)
        if isinstance(cont, dict):
            raw.extend(_shelf_items(cont))
            if not token:
                token = _continuation_token(cont)
    sl = cc.get("sectionListContinuation")
    if isinstance(sl, dict):
        its, tok = _shelf_raw_items(sl.get("contents"))
        raw.extend(its)
        if not token:
            token = tok or _continuation_token(sl)
    if not raw:
        for key, cont in cc.items():
            if isinstance(cont, dict) and isinstance(cont.get("contents"), list):
                raw.extend(cont["contents"])
                if not token:
                    token = _continuation_token(cont)
                break
    return raw, token


def _request_search_raw(query, params, continuation=None):
    resp = _post_innertube(SEARCH_URL, _search_payload(query, params, continuation))
    if resp.status_code != 200:
        raise ValueError("YouTube Music search HTTP %s" % resp.status_code)
    try:
        return json.loads(resp.text)
    except (ValueError, TypeError):
        return {}


def _parse_library_items(raw_items, filter_name):
    out = []
    for item in raw_items:
        inner = item.get("musicResponsiveListItemRenderer") if isinstance(item, dict) else None
        if not isinstance(inner, dict):
            continue
        parsed = parse_song_item(inner) if filter_name == "songs" else parse_collection_item(inner, filter_name)
        if parsed is not None:
            out.append(parsed)
    return out


def _norm_words(text):
    s = unicodedata.normalize("NFKD", str(text or ""))
    s = "".join(ch for ch in s if not unicodedata.combining(ch))
    return re.findall(r"[a-z0-9]+", s.lower())


EP_NOISE_RE = re.compile(
    r"\b(karaoke|karok[eê]|in the style of|made famous|originally performed|tribute|tributo|"
    r"backing|playback|instrumental|performancia|perform[aâ]ncia|covers?)\b",
    re.I,
)


def _filter_ep_items(raw_items, query):
    q_words = [w for w in _norm_words(query) if w != "ep"]
    if not q_words:
        q_words = _norm_words(query)
    candidates = []
    seen = set()
    for item in raw_items:
        inner = item.get("musicResponsiveListItemRenderer") if isinstance(item, dict) else None
        if not isinstance(inner, dict):
            continue
        parsed = parse_collection_item(inner, "albums")
        if parsed is None:
            continue
        if (parsed.get("subtype") or "").strip().lower() != "ep":
            continue
        full = flex_text(inner, 1)
        ps = split_parts(full)
        artist = part_or(ps, 1) if len(ps) > 1 else ""
        title = parsed["title"]
        hay = set(_norm_words(title + " " + full))
        if q_words and not all(w in hay for w in q_words):
            continue
        if EP_NOISE_RE.search(title + " " + full):
            continue
        artist_words = _norm_words(artist)
        title_words = _norm_words(title)
        if q_words and artist_words == q_words:
            score = 3
        elif q_words and all(w in artist_words for w in q_words):
            score = 2
        elif q_words and all(w in title_words for w in q_words):
            score = 1
        else:
            score = 0
        key = parsed.get("id")
        if key in seen:
            continue
        seen.add(key)
        candidates.append((score, parsed))
    if not candidates:
        return []
    best = max(s for s, _ in candidates)
    if best >= 2:
        return [p for s, p in candidates if s == best]
    return [p for s, p in candidates if s >= 1]


def _dedup_items(items):
    out = []
    seen = set()
    for it in items:
        key = (it.get("kind"), it.get("id"))
        if key in seen:
            continue
        seen.add(key)
        out.append(it)
    return out


def parse_library_raw(raw, filter_name):
    try:
        root = json.loads(raw)
    except (ValueError, TypeError):
        return []
    raw_items, _token = _search_raw_page(root)
    if filter_name == "eps":
        return _dedup_items(_filter_ep_items(raw_items, ""))
    return _parse_library_items(raw_items, filter_name)


def search_library_page(q, filter_name, continuation=None):
    params = filter_params(filter_name)
    request_q = q
    if filter_name == "eps" and not re.search(r"\bep\b", q or "", re.I):
        request_q = (q or "") + " ep"
    root = _request_search_raw(request_q, params, continuation)
    if continuation:
        raw_items, next_token = _search_continuation_raw(root)
    else:
        raw_items, next_token = _search_raw_page(root)
    if filter_name != "eps":
        return {"items": _parse_library_items(raw_items, filter_name), "next": next_token or ""}
    items = _filter_ep_items(raw_items, q)
    loops = 0
    while not items and next_token and loops < 3:
        root = _request_search_raw(request_q, params, next_token)
        raw_items, next_token = _search_continuation_raw(root)
        items = _filter_ep_items(raw_items, q)
        loops += 1
    return {"items": _dedup_items(items), "next": next_token or ""}


def search_library(q, filter_name):
    try:
        return search_library_page(q, filter_name).get("items", [])
    except (requests.RequestException, ValueError):
        return []


# ---- browse pages (artist / album / playlist) ----

def tabs_sections(root):
    for renderer in ("twoColumnBrowseResultsRenderer", "singleColumnBrowseResultsRenderer"):
        tabs = dig(root, ["contents", renderer, "tabs"])
        if isinstance(tabs, list):
            if len(tabs) == 0:
                return []
            secs = dig(tabs[0], ["tabRenderer", "content", "sectionListRenderer", "contents"])
            return secs if isinstance(secs, list) else []
    return []


def secondary_sections(root):
    secs = dig(root, [
        "contents", "twoColumnBrowseResultsRenderer", "secondaryContents",
        "sectionListRenderer", "contents",
    ])
    return secs if isinstance(secs, list) else []


def header_of(root):
    h = dig(root, ["header", "musicImmersiveHeaderRenderer"])
    if isinstance(h, dict):
        return h
    for sec in tabs_sections(root):
        if isinstance(sec, dict) and isinstance(sec.get("musicResponsiveHeaderRenderer"), dict):
            return sec["musicResponsiveHeaderRenderer"]
    return None


def header_text(header, key):
    return runs_text(header.get(key)) if isinstance(header, dict) else ""


def parse_browse_track(item, kind, album_artist):
    video_id = nested_string(item, "playlistItemData", "videoId")
    if video_id is None:
        return None
    title = flex_text(item, 0)
    col1 = flex_text(item, 1)
    col3 = flex_text(item, 3)
    dur = fixed_text(item, 0)
    if kind == "playlist":
        artist = col1
    else:
        artist = album_artist if col1 == "" else col1
    if kind == "artist":
        sub = dur if col3 == "" else col3
    else:
        sub = dur
    if title == "":
        return None
    return {"id": video_id, "title": title, "artist": artist, "subtitle": sub}


def _shelf_items(shelf):
    items = shelf.get("contents") if isinstance(shelf, dict) else None
    return items if isinstance(items, list) else []


def _deep_continuation_token(node, depth=0):
    if depth > 5:
        return ""
    tok = _continuation_token(node) if isinstance(node, dict) else ""
    if tok:
        return tok
    if isinstance(node, dict):
        for key in (
            "musicCarouselShelfRenderer", "musicShelfRenderer", "musicPlaylistShelfRenderer",
            "gridRenderer", "sectionListContinuation", "musicShelfContinuation",
            "musicPlaylistShelfContinuation", "musicCarouselShelfContinuation", "gridContinuation",
            "contents", "items",
        ):
            if key in node:
                tok = _deep_continuation_token(node[key], depth + 1)
                if tok:
                    return tok
    elif isinstance(node, list):
        for item in node[:8]:
            tok = _deep_continuation_token(item, depth + 1)
            if tok:
                return tok
    return ""


def collect_browse_tracks_page(sections, kind, album_artist):
    out = []
    token = ""
    for section in sections:
        if not isinstance(section, dict):
            continue
        for key in ("musicShelfRenderer", "musicPlaylistShelfRenderer"):
            shelf = section.get(key)
            if isinstance(shelf, dict):
                for item in _shelf_items(shelf):
                    inner = item.get("musicResponsiveListItemRenderer") if isinstance(item, dict) else None
                    if isinstance(inner, dict):
                        t = parse_browse_track(inner, kind, album_artist)
                        if t is not None:
                            out.append(t)
                if not token:
                    token = _continuation_token(shelf)
    return out, token


def collect_browse_tracks(sections, kind, album_artist):
    return collect_browse_tracks_page(sections, kind, album_artist)[0]


def find_description_shelf(sections):
    for section in sections:
        if isinstance(section, dict) and isinstance(section.get("musicDescriptionShelfRenderer"), dict):
            return section["musicDescriptionShelfRenderer"]
    return None


def shelf_playlist_id(sections):
    for section in sections:
        if not isinstance(section, dict):
            continue
        bid = dig(section, ["musicShelfRenderer", "bottomEndpoint", "browseEndpoint", "browseId"])
        if isinstance(bid, str):
            return bid
    return None


def thumb_from_thumbnails(node):
    arr = dig(node, ["thumbnails"])
    if isinstance(arr, list) and len(arr) > 0:
        return string_field(arr[0], "url") or ""
    return ""


def two_row_thumb(item):
    th = dig(item, ["thumbnailRenderer", "musicThumbnailRenderer", "thumbnail"])
    if isinstance(th, dict):
        return thumb_from_thumbnails(th)
    return ""


def list_item_thumb(item, video_id):
    th = dig(item, ["thumbnail", "musicThumbnailRenderer", "thumbnail"])
    if isinstance(th, dict):
        u = thumb_from_thumbnails(th)
        return u if u != "" else thumb_or_default("", video_id)
    return thumb_or_default("", video_id)


def plural_kind(k):
    return {"album": "albums", "song": "songs", "artist": "artists", "playlist": "playlists"}.get(k, k)


def parse_top_song_item(item):
    video_id = nested_string(item, "playlistItemData", "videoId")
    if video_id is None:
        return None
    title = flex_text(item, 0)
    if title == "":
        return None
    return {
        "kind": "song",
        "id": video_id,
        "title": title,
        "subtitle": flex_text(item, 1),
        "detail": flex_text(item, 3),
        "duration": fixed_text(item, 0),
        "thumb": list_item_thumb(item, video_id),
        "subtype": "",
    }


def parse_two_row_item(item, default_kind):
    title = runs_text(item.get("title")) if isinstance(item, dict) else ""
    subtitle = runs_text(item.get("subtitle")) if isinstance(item, dict) else ""
    thumb = two_row_thumb(item)
    if title == "":
        return None
    video_id = dig(item, ["navigationEndpoint", "watchEndpoint", "videoId"])
    if isinstance(video_id, str):
        return {
            "kind": "song",
            "id": video_id,
            "title": title,
            "subtitle": subtitle,
            "detail": "",
            "duration": "",
            "thumb": thumb,
            "subtype": "",
        }
    browse_id = dig(item, ["navigationEndpoint", "browseEndpoint", "browseId"])
    if not isinstance(browse_id, str):
        return None
    ptype = dig(item, [
        "navigationEndpoint", "browseEndpoint", "browseEndpointContextSupportedConfigs",
        "browseEndpointContextMusicConfig", "pageType",
    ])
    if ptype == "MUSIC_PAGE_TYPE_ALBUM":
        kind = "album"
    elif ptype == "MUSIC_PAGE_TYPE_ARTIST":
        kind = "artist"
    elif ptype == "MUSIC_PAGE_TYPE_PLAYLIST":
        kind = "playlist"
    else:
        kind = default_kind
    if kind == "album":
        first = part_or(split_parts(subtitle), 0)
        if first == "EP":
            subtype = "EP"
        elif first == "Single":
            subtype = "Single"
        else:
            subtype = "Álbum"
    elif kind == "artist":
        subtype = "Artista"
    elif kind == "playlist":
        subtype = "Playlist"
    else:
        subtype = ""
    return {
        "kind": kind,
        "id": browse_id,
        "title": title,
        "subtitle": subtitle,
        "detail": "",
        "duration": "",
        "thumb": thumb,
        "subtype": subtype,
    }


def parse_carousel_section(section):
    carousel = section.get("musicCarouselShelfRenderer") if isinstance(section, dict) else None
    if not isinstance(carousel, dict):
        return None
    title = runs_text(dig(carousel, ["header", "musicCarouselShelfBasicHeaderRenderer", "title"]))
    items = []
    k = ""
    contents = carousel.get("contents")
    if isinstance(contents, list):
        for item in contents:
            inner = item.get("musicTwoRowItemRenderer") if isinstance(item, dict) else None
            if isinstance(inner, dict):
                it = parse_two_row_item(inner, "")
                if it is not None:
                    if k == "":
                        k = it["kind"]
                    items.append(it)
    if len(items) == 0 or k == "":
        return None
    out = {"title": title, "kind": plural_kind(k), "items": items}
    tok = _continuation_token(carousel) or _continuation_token(section)
    if tok:
        out["next"] = tok
    return out


def shelf_song_items(sections):
    out = []
    for section in sections:
        shelf = section.get("musicShelfRenderer") if isinstance(section, dict) else None
        if isinstance(shelf, dict):
            for item in _shelf_items(shelf):
                inner = item.get("musicResponsiveListItemRenderer") if isinstance(item, dict) else None
                if isinstance(inner, dict):
                    it = parse_top_song_item(inner)
                    if it is not None:
                        out.append(it)
    return out


def fetch_browse_raw(browse_id, params):
    payload = {"context": search_context(), "browseId": browse_id, "params": params}
    try:
        resp = _post_innertube(BROWSE_URL, payload)
    except requests.RequestException:
        return ""
    return resp.text if resp.status_code == 200 else ""


def _browse_shelves_from_root(root):
    shelves = []
    if not isinstance(root, dict):
        return shelves
    direct = root.get("contents")
    if isinstance(direct, dict):
        for key in ("musicPlaylistShelfRenderer", "musicShelfRenderer"):
            shelf = direct.get(key)
            if isinstance(shelf, dict):
                shelves.append(shelf)
    for renderer in ("twoColumnBrowseResultsRenderer", "singleColumnBrowseResultsRenderer"):
        tabs = dig(root, ["contents", renderer, "tabs"])
        if isinstance(tabs, list) and tabs:
            secs = dig(tabs[0], ["tabRenderer", "content", "sectionListRenderer", "contents"])
            for section in secs if isinstance(secs, list) else []:
                if isinstance(section, dict):
                    for key in ("musicPlaylistShelfRenderer", "musicShelfRenderer"):
                        shelf = section.get(key)
                        if isinstance(shelf, dict):
                            shelves.append(shelf)
        secondary = dig(root, ["contents", renderer, "secondaryContents", "sectionListRenderer", "contents"])
        for section in secondary if isinstance(secondary, list) else []:
            if isinstance(section, dict):
                for key in ("musicPlaylistShelfRenderer", "musicShelfRenderer"):
                    shelf = section.get(key)
                    if isinstance(shelf, dict):
                        shelves.append(shelf)
    return shelves


def fetch_top_songs_page(playlist_id):
    try:
        root = json.loads(fetch_browse_raw(playlist_id, ""))
    except (ValueError, TypeError):
        return {"items": [], "next": ""}
    out = []
    next_token = ""
    for shelf in _browse_shelves_from_root(root):
        for item in _shelf_items(shelf):
            inner = item.get("musicResponsiveListItemRenderer") if isinstance(item, dict) else None
            if isinstance(inner, dict):
                it = parse_top_song_item(inner)
                if it is not None:
                    out.append(it)
        if not next_token:
            next_token = _continuation_token(shelf)
    return {"items": _dedup_items(out), "next": next_token or ""}


def fetch_top_songs_items(playlist_id):
    return fetch_top_songs_page(playlist_id)["items"]


def parse_discography_page(raw, default_kind):
    try:
        root = json.loads(raw)
    except (ValueError, TypeError):
        return {"items": [], "next": ""}
    tabs = dig(root, ["contents", "singleColumnBrowseResultsRenderer", "tabs"])
    if not isinstance(tabs, list) or len(tabs) == 0:
        return {"items": [], "next": ""}
    sections = dig(tabs[0], ["tabRenderer", "content", "sectionListRenderer", "contents"])
    if not isinstance(sections, list):
        return {"items": [], "next": ""}
    out = []
    next_token = ""
    for section in sections:
        if not isinstance(section, dict):
            continue
        grid = section.get("gridRenderer")
        if isinstance(grid, dict):
            items = grid.get("items")
            if isinstance(items, list):
                for item in items:
                    inner = item.get("musicTwoRowItemRenderer") if isinstance(item, dict) else None
                    if isinstance(inner, dict):
                        it = parse_two_row_item(inner, default_kind)
                        if it is not None:
                            out.append(it)
            if not next_token:
                next_token = _continuation_token(grid)
        shelf = section.get("musicShelfRenderer")
        if isinstance(shelf, dict):
            for item in _shelf_items(shelf):
                inner = item.get("musicTwoRowItemRenderer") if isinstance(item, dict) else None
                if isinstance(inner, dict):
                    it = parse_two_row_item(inner, default_kind)
                    if it is not None:
                        out.append(it)
            if not next_token:
                next_token = _continuation_token(shelf)
    if not next_token:
        sl = dig(tabs[0], ["tabRenderer", "content", "sectionListRenderer"])
        if isinstance(sl, dict):
            next_token = _continuation_token(sl)
    return {"items": _dedup_items(out), "next": next_token or ""}


def parse_discography_raw(raw, default_kind):
    return parse_discography_page(raw, default_kind)["items"]


def artist_sections(root, sections, artist_id):
    out = []
    pid = shelf_playlist_id(sections)
    top_next = ""
    if pid is not None:
        fetched = fetch_top_songs_page(pid)
        top_items = fetched["items"] if len(fetched["items"]) > 0 else shelf_song_items(sections)
        top_next = fetched["next"] if len(fetched["items"]) > 0 else ""
    else:
        top_items = shelf_song_items(sections)
    if len(top_items) > 0:
        sec = {"title": "Top músicas", "kind": "songs", "items": top_items}
        if top_next:
            sec["next"] = top_next
        out.append(sec)
    alb_page = parse_discography_page(
        fetch_browse_raw("MPAD" + artist_id, "ggMIegYIARoCAQI%3D"), "album"
    )
    single_page = parse_discography_page(
        fetch_browse_raw("MPAD" + artist_id, "ggMIegYIAhoCAQI%3D"), "album"
    )
    alb_items = alb_page["items"]
    single_items = single_page["items"]
    if len(alb_items) > 0:
        sec = {"title": "Álbuns", "kind": "albums", "items": alb_items}
        if alb_page["next"]:
            sec["next"] = alb_page["next"]
        out.append(sec)
    if len(single_items) > 0:
        sec = {"title": "Singles e EPs", "kind": "albums", "items": single_items}
        if single_page["next"]:
            sec["next"] = single_page["next"]
        out.append(sec)
    has_disc = len(alb_items) > 0 or len(single_items) > 0
    for section in sections:
        bs = parse_carousel_section(section)
        if bs is not None:
            if has_disc and bs["kind"] == "albums":
                continue
            out.append(bs)
    return out


def parse_browse_raw(raw, kind, page_id):
    empty = {
        "kind": kind, "id": page_id, "title": "", "subtitle": "", "thumb": "",
        "description": "", "meta": "", "tracks": [], "sections": [],
        "tracksNext": "", "nextSections": "",
    }
    try:
        root = json.loads(raw) if raw else None
    except (ValueError, TypeError):
        root = None
    if not isinstance(root, dict):
        return empty
    title_s = ""
    subtitle_s = ""
    thumb_s = ""
    album_artist = ""
    meta_s = ""
    desc_s = ""
    sections_raw = tabs_sections(root)
    header = header_of(root)
    if isinstance(header, dict):
        title_s = header_text(header, "title")
        hsub = header_text(header, "subtitle")
        strap = header_text(header, "straplineTextOne")
        second = header_text(header, "secondSubtitle")
        monthly = runs_text(header.get("monthlyListenerCount")) if isinstance(header.get("monthlyListenerCount"), dict) else ""
        thumb_s = thumbnail_url(header)
        album_artist = strap
        meta_s = monthly if kind == "artist" else ""
        if kind == "artist":
            subtitle_s = "Artista" if monthly == "" else "Artista • " + monthly
        else:
            parts = []
            if hsub != "":
                parts.append(hsub)
            if strap != "":
                parts.append(strap)
            if second != "":
                parts.append(second)
            subtitle_s = " • ".join(parts)
    ds = find_description_shelf(sections_raw)
    if isinstance(ds, dict):
        dtext = runs_text(ds.get("description")) if isinstance(ds.get("description"), dict) else ""
        desc_s = dtext if kind == "artist" else ""
    sections = tabs_sections(root) if kind == "artist" else secondary_sections(root)
    tracks, tracks_next = collect_browse_tracks_page(sections, kind, album_artist)
    extra = artist_sections(root, sections_raw, page_id) if kind == "artist" else []
    next_sections = ""
    if kind == "artist":
        for renderer in ("twoColumnBrowseResultsRenderer", "singleColumnBrowseResultsRenderer"):
            tabs = dig(root, ["contents", renderer, "tabs"])
            if isinstance(tabs, list) and tabs:
                sl = dig(tabs[0], ["tabRenderer", "content", "sectionListRenderer"])
                if isinstance(sl, dict):
                    next_sections = _continuation_token(sl)
                    break
    else:
        for renderer in ("twoColumnBrowseResultsRenderer", "singleColumnBrowseResultsRenderer"):
            sl = dig(root, ["contents", renderer, "secondaryContents", "sectionListRenderer"])
            if isinstance(sl, dict):
                next_sections = _continuation_token(sl)
                if next_sections:
                    break
    return {
        "kind": kind,
        "id": page_id,
        "title": title_s,
        "subtitle": subtitle_s,
        "thumb": thumb_s,
        "description": desc_s,
        "meta": meta_s,
        "tracks": tracks,
        "sections": extra,
        "tracksNext": tracks_next or "",
        "nextSections": next_sections or "",
    }


def browse(kind, page_id):
    payload = {"context": search_context(), "browseId": page_id}
    try:
        resp = _post_innertube(BROWSE_URL, payload)
    except requests.RequestException:
        return parse_browse_raw("", kind, page_id)
    if resp.status_code != 200:
        return parse_browse_raw("", kind, page_id)
    return parse_browse_raw(resp.text, kind, page_id)


def _collect_continuation_renderers(node, out, depth=0):
    if depth > 7:
        return
    if isinstance(node, dict):
        inner = node.get("musicResponsiveListItemRenderer")
        if isinstance(inner, dict):
            out.append(("responsive", inner))
            return
        inner = node.get("musicTwoRowItemRenderer")
        if isinstance(inner, dict):
            out.append(("two_row", inner))
            return
        for key in ("contents", "items"):
            if isinstance(node.get(key), (list, dict)):
                _collect_continuation_renderers(node[key], out, depth + 1)
        cc = node.get("continuationContents")
        if isinstance(cc, dict):
            _collect_continuation_renderers(cc, out, depth + 1)
    elif isinstance(node, list):
        for item in node:
            _collect_continuation_renderers(item, out, depth + 1)


def _continuation_sections(root):
    out = []
    cc = _dict(root.get("continuationContents"))
    containers = []
    sl = cc.get("sectionListContinuation")
    if isinstance(sl, dict):
        containers.extend(_list(sl.get("contents")))
    if isinstance(cc.get("contents"), list):
        containers.extend(cc["contents"])
    for section in containers:
        if not isinstance(section, dict):
            continue
        carousel = parse_carousel_section(section)
        if carousel is not None:
            out.append(carousel)
            continue
        for key in ("musicShelfRenderer", "musicPlaylistShelfRenderer"):
            shelf = section.get(key)
            if not isinstance(shelf, dict):
                continue
            items = []
            for item in _shelf_items(shelf):
                inner = item.get("musicTwoRowItemRenderer") if isinstance(item, dict) else None
                if isinstance(inner, dict):
                    it = parse_two_row_item(inner, "")
                    if it is not None:
                        items.append(it)
            if items:
                sec = {
                    "title": runs_text(shelf.get("title")),
                    "kind": plural_kind(items[0]["kind"]),
                    "items": items,
                }
                tok = _continuation_token(shelf)
                if tok:
                    sec["next"] = tok
                out.append(sec)
    return out


def _continuation_next_token(root):
    cc = _dict(root.get("continuationContents"))
    if cc:
        for cont in cc.values():
            if isinstance(cont, dict):
                tok = _continuation_token(cont) or _deep_continuation_token(cont.get("contents"), 1)
                if tok:
                    return tok
    return _continuation_token(root)


def _browse_item_kind(item_kind, page_kind):
    raw = (item_kind or "").strip().lower()
    if raw in ("song", "songs"):
        return "song"
    if raw in ("album", "albums"):
        return "album"
    if raw in ("artist", "artists"):
        return "artist"
    if raw in ("playlist", "playlists"):
        return "playlist"
    if raw in ("track", "tracks"):
        return "track"
    if page_kind == "artist":
        return "song"
    return "track"


def parse_browse_continuation(root, kind, item_kind=None):
    ik = _browse_item_kind(item_kind, kind)
    renderers = []
    cc = _dict(root.get("continuationContents"))
    if cc:
        _collect_continuation_renderers(cc, renderers)
    else:
        _collect_continuation_renderers(root, renderers)
    items = []
    seen = set()
    for rtype, inner in renderers:
        parsed = None
        if rtype == "responsive":
            if ik == "song":
                parsed = parse_top_song_item(inner)
            else:
                parsed = parse_browse_track(inner, kind if kind in ("playlist", "album", "artist") else "playlist", "")
        else:
            default_kind = ik if ik in ("album", "artist", "playlist") else ""
            parsed = parse_two_row_item(inner, default_kind)
        if parsed is None:
            continue
        key = parsed.get("id")
        if key in seen:
            continue
        seen.add(key)
        items.append(parsed)
    sections = _continuation_sections(root)
    return {"items": items, "sections": sections, "next": _continuation_next_token(root)}


def browse_continuation(kind, token, item_kind=None):
    payload = {"context": search_context(), "continuation": token}
    try:
        resp = _post_innertube(BROWSE_URL, payload)
    except requests.RequestException:
        return {"items": [], "sections": [], "next": ""}
    if resp.status_code != 200:
        return {"items": [], "sections": [], "next": ""}
    try:
        root = json.loads(resp.text)
    except (ValueError, TypeError):
        return {"items": [], "sections": [], "next": ""}
    if not isinstance(root, dict):
        return {"items": [], "sections": [], "next": ""}
    return parse_browse_continuation(root, kind, item_kind)


# ---------------------------------------------------------------------------
# Audio resolution + proxy
# ---------------------------------------------------------------------------

def watch_url(video_id):
    return MUSIC_ORIGIN + "/watch?v=" + video_id


def cookies_path():
    configured = os.environ.get("GUN_COOKIES", "").strip()
    if configured:
        return configured if os.path.isfile(configured) else ""
    home = os.environ.get("HOME") or str(Path.home())
    appdata = os.environ.get("APPDATA", "")
    candidates = [os.path.join(home, ".config", "gun", "cookies.txt")]
    if appdata:
        candidates.insert(0, os.path.join(appdata, "gUn", "cookies.txt"))
    for candidate in candidates:
        if os.path.isfile(candidate):
            return candidate
    return ""


def cookies_from_browser():
    return os.environ.get("GUN_COOKIES_FROM_BROWSER", "").strip()


def cookie_header():
    path = cookies_path()
    if not path:
        return ""
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            text = f.read()
    except OSError:
        return ""
    out = []
    for line in text.splitlines():
        trimmed = line.strip()
        if not trimmed:
            continue
        clean = trimmed
        if trimmed.startswith("#HttpOnly_"):
            clean = trimmed[len("#HttpOnly_"):]
        fields = clean.split("\t")
        if len(fields) < 7:
            continue
        domain, name, value = fields[0], fields[5], fields[6]
        if name and (domain.endswith("youtube.com") or domain.endswith("google.com")):
            out.append(name + "=" + value)
    return "; ".join(out)


REQUEST_MAX_BYTES = 2 * 1024 * 1024
GOOGLE_CLIENT_ID_PLACEHOLDER = "COLE_SEU_CLIENT_ID.apps.googleusercontent.com"
GOOGLE_CLIENT_SECRET_PLACEHOLDER = "COLE_SEU_CLIENT_SECRET"
GOOGLE_AUTH_URL = "https://accounts.google.com/o/oauth2/v2/auth"
GOOGLE_TOKEN_URL = "https://oauth2.googleapis.com/token"
GOOGLE_USERINFO_URL = "https://openidconnect.googleapis.com/v1/userinfo"
GOOGLE_OAUTH_SCOPES = "openid email profile https://www.googleapis.com/auth/youtube.readonly"
YOUTUBE_API_BASE = "https://www.googleapis.com/youtube/v3"

_oauth_lock = threading.Lock()
_oauth_pending = None
_oauth_last_error = ""


def _oauth_data_dir():
    appdata = os.environ.get("APPDATA", "")
    if appdata:
        return os.path.join(appdata, "gUn")
    home = os.environ.get("HOME") or str(Path.home())
    return os.path.join(home, ".config", "gun")


def oauth_token_path():
    return os.path.join(_oauth_data_dir(), "oauth_token.json")


def _oauth_client_file_candidates():
    appdata = os.environ.get("APPDATA", "")
    home = os.environ.get("HOME") or str(Path.home())
    paths = []
    if appdata:
        paths.append(os.path.join(appdata, "gUn", "google_client.json"))
    if home:
        paths.append(os.path.join(home, ".config", "gun", "google_client.json"))
    return paths


def google_oauth_config():
    """Read OAuth client credentials from env or Google's downloaded google_client.json.

    Replace GOOGLE_CLIENT_ID_PLACEHOLDER (or set GUN_GOOGLE_CLIENT_ID /
    GUN_GOOGLE_CLIENT_SECRET, or save the Google Cloud "Desktop app" JSON as
    %APPDATA%\\gUn\\google_client.json).
    """
    client_id = os.environ.get("GUN_GOOGLE_CLIENT_ID", "").strip()
    client_secret = os.environ.get("GUN_GOOGLE_CLIENT_SECRET", "").strip()
    source = "env" if client_id else "placeholder"
    config_path = ""
    candidates = _oauth_client_file_candidates()
    if not client_id:
        for path in candidates:
            if not os.path.isfile(path):
                continue
            try:
                with open(path, "r", encoding="utf-8") as f:
                    data = json.load(f)
                if isinstance(data, dict):
                    inner = data.get("installed") if isinstance(data.get("installed"), dict) else data.get("web")
                    if not isinstance(inner, dict):
                        inner = data
                    client_id = str(inner.get("client_id") or "").strip()
                    client_secret = str(inner.get("client_secret") or client_secret or "").strip()
                    config_path = path
                    if client_id:
                        source = "file"
                        break
            except (OSError, ValueError):
                continue
    if (
        not client_id
        or client_id == GOOGLE_CLIENT_ID_PLACEHOLDER
        or client_id.startswith("COLE_")
        or client_id.startswith("SEU_")
    ):
        client_id = ""
        source = "placeholder"
    if (
        client_secret == GOOGLE_CLIENT_SECRET_PLACEHOLDER
        or client_secret.startswith("COLE_")
        or client_secret.startswith("SEU_")
    ):
        client_secret = ""
    return {
        "configured": bool(client_id),
        "client_id": client_id,
        "client_secret": client_secret,
        "source": source if client_id else "placeholder",
        "config_path": config_path,
        "expected_config_path": candidates[0] if candidates else "",
        "placeholder": GOOGLE_CLIENT_ID_PLACEHOLDER,
    }


def _load_oauth_tokens():
    path = oauth_token_path()
    if not os.path.isfile(path):
        return {}
    try:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
        return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


def _save_oauth_tokens(tok):
    path = oauth_token_path()
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        json.dump(tok, f, ensure_ascii=False, indent=2)
    try:
        os.chmod(tmp, 0o600)
    except OSError:
        pass
    os.replace(tmp, path)
    try:
        os.chmod(path, 0o600)
    except OSError:
        pass


def account_status():
    cfg = google_oauth_config()
    tok = _load_oauth_tokens()
    connected = bool(tok.get("refresh_token") or tok.get("access_token"))
    with _oauth_lock:
        pending = bool(_oauth_pending and not _oauth_pending.get("cancelled"))
        last_error = _oauth_last_error
    return {
        "mode": "google" if connected else "anonymous",
        "connected": connected,
        "configured": cfg["configured"],
        "client_id_source": cfg["source"],
        "client_config_path": cfg["config_path"] or cfg["expected_config_path"],
        "placeholder": cfg["placeholder"],
        "email": str(tok.get("email") or "") if connected else "",
        "name": str(tok.get("name") or "") if connected else "",
        "picture": str(tok.get("picture") or "") if connected else "",
        "scope": str(tok.get("scope") or "") if connected else "",
        "has_refresh_token": bool(tok.get("refresh_token")),
        "token_path": oauth_token_path(),
        "pending": pending,
        "last_error": last_error if (not pending and last_error) else "",
    }


def _decode_jwt_payload(token):
    try:
        parts = str(token or "").split(".")
        if len(parts) < 2:
            return {}
        padded = parts[1] + "=" * (-len(parts[1]) % 4)
        raw = base64.urlsafe_b64decode(padded.encode("ascii"))
        data = json.loads(raw.decode("utf-8"))
        return data if isinstance(data, dict) else {}
    except (ValueError, TypeError, UnicodeDecodeError):
        return {}


def _fetch_google_profile(access_token):
    try:
        resp = requests.get(
            GOOGLE_USERINFO_URL,
            headers={"Authorization": "Bearer " + access_token, "Accept": "application/json"},
            timeout=HTTP_TIMEOUT,
        )
        if resp.status_code == 200:
            data = resp.json()
            if isinstance(data, dict):
                return data
    except (requests.RequestException, ValueError):
        pass
    return {}


def _complete_google_login(code, redirect_uri, verifier, cfg):
    data = {
        "code": code,
        "client_id": cfg["client_id"],
        "redirect_uri": redirect_uri,
        "grant_type": "authorization_code",
        "code_verifier": verifier,
    }
    if cfg.get("client_secret"):
        data["client_secret"] = cfg["client_secret"]
    try:
        resp = requests.post(
            GOOGLE_TOKEN_URL,
            data=data,
            headers={"Accept": "application/json"},
            timeout=20,
        )
    except requests.RequestException as exc:
        raise ValueError("Falha de rede ao conectar ao Google: %s" % exc)
    try:
        body = resp.json()
    except ValueError:
        body = {}
    if resp.status_code != 200 or not isinstance(body, dict) or not body.get("access_token"):
        err = ""
        if isinstance(body, dict):
            err = body.get("error_description") or body.get("error") or ""
        raise ValueError("Google recusou o login: %s" % (err or ("HTTP %s" % resp.status_code)))
    existing = _load_oauth_tokens()
    profile = _fetch_google_profile(body["access_token"])
    if not profile:
        profile = _decode_jwt_payload(body.get("id_token"))
    expires_in = 3600
    try:
        expires_in = int(body.get("expires_in") or 3600)
    except (TypeError, ValueError):
        pass
    tok = {
        "access_token": str(body.get("access_token") or ""),
        "refresh_token": str(body.get("refresh_token") or existing.get("refresh_token") or ""),
        "token_type": str(body.get("token_type") or "Bearer"),
        "expires_at": time.time() + expires_in,
        "scope": str(body.get("scope") or ""),
        "email": str(profile.get("email") or existing.get("email") or ""),
        "name": str(profile.get("name") or existing.get("name") or ""),
        "picture": str(profile.get("picture") or existing.get("picture") or ""),
    }
    _save_oauth_tokens(tok)
    return tok


class _OAuthCallbackHandler(BaseHTTPRequestHandler):
    pending = None

    def _reply(self, status, title, text):
        html = (
            "<!doctype html><html lang=\"pt-BR\"><head><meta charset=\"utf-8\">"
            "<title>gUn</title><style>body{background:#050505;color:#f5f5f5;"
            "font-family:system-ui,sans-serif;display:grid;place-items:center;"
            "min-height:100vh;margin:0}main{max-width:520px;padding:24px;"
            "border:1px solid #333;border-radius:12px;background:#0b0b0c}"
            "h1{font-size:18px;margin:0 0 8px}p{margin:0;color:#a3a3a8;line-height:1.5}"
            "</style></head><body><main><h1>" + title + "</h1><p>" + text + "</p></main></body></html>"
        )
        data = html.encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        parsed = urlsplit(self.path)
        if parsed.path != "/oauth/callback":
            self._reply(404, "gUn", "Rota não encontrada.")
            return
        qs = parse_qs(parsed.query)
        pending = self.pending or {}
        if qs.get("error"):
            err = (qs.get("error_description") or qs.get("error") or ["erro"])[0]
            with _oauth_lock:
                pending["error"] = "Autorização Google negada: " + str(err)[:300]
            self._reply(400, "Login não concluído", "Autorização negada ou cancelada. Volte ao gUn e tente novamente.")
            return
        state = (qs.get("state") or [""])[0]
        if state != pending.get("state"):
            self._reply(400, "Login inválido", "O estado OAuth não confere. Feche esta aba e tente novamente pelo gUn.")
            return
        code = (qs.get("code") or [""])[0]
        if not code:
            self._reply(400, "Login inválido", "Não recebi o código de autorização do Google.")
            return
        with _oauth_lock:
            pending["code"] = code
        self._reply(200, "Login concluído", "Pode voltar ao gUn. Esta janela já pode ser fechada.")

    def log_message(self, fmt, *args):
        pass


def _oauth_flow_worker(server, pending, cfg):
    global _oauth_pending, _oauth_last_error
    deadline = time.time() + 180
    try:
        server.timeout = 1.0
        while time.time() < deadline:
            with _oauth_lock:
                code = pending.get("code")
                err = pending.get("error")
                cancelled = pending.get("cancelled")
            if code or err or cancelled:
                break
            try:
                server.handle_request()
            except OSError:
                break
        with _oauth_lock:
            code = pending.get("code")
            err = pending.get("error")
            cancelled = pending.get("cancelled")
        if cancelled:
            return
        if code:
            _complete_google_login(code, pending.get("redirect_uri", ""), pending.get("verifier", ""), cfg)
        elif err:
            raise ValueError(str(err))
        else:
            raise ValueError("Tempo esgotado aguardando o login Google no navegador.")
    except Exception as exc:
        with _oauth_lock:
            _oauth_last_error = str(exc) or exc.__class__.__name__
    finally:
        try:
            server.server_close()
        except OSError:
            pass
        with _oauth_lock:
            if _oauth_pending is pending:
                _oauth_pending = None


def start_google_login():
    global _oauth_pending, _oauth_last_error
    cfg = google_oauth_config()
    if not cfg["configured"]:
        raise ValueError(
            "Login Google não configurado. Defina GUN_GOOGLE_CLIENT_ID/GUN_GOOGLE_CLIENT_SECRET "
            "ou salve o JSON do cliente Desktop em " + (cfg.get("expected_config_path") or "google_client.json") + "."
        )
    state = secrets.token_urlsafe(32)
    verifier = secrets.token_urlsafe(64)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode("ascii")).digest()).rstrip(b"=").decode("ascii")
    try:
        server = ThreadingHTTPServer(("127.0.0.1", 0), _OAuthCallbackHandler)
    except OSError as exc:
        raise ValueError("Não foi possível abrir a porta local do callback OAuth: %s" % exc)
    port = server.server_address[1]
    redirect_uri = "http://127.0.0.1:%d/oauth/callback" % port
    pending = {
        "state": state,
        "verifier": verifier,
        "redirect_uri": redirect_uri,
        "code": None,
        "error": "",
        "cancelled": False,
    }
    server.RequestHandlerClass = type("OAuthCallbackHandler", (_OAuthCallbackHandler,), {"pending": pending})
    params = {
        "client_id": cfg["client_id"],
        "redirect_uri": redirect_uri,
        "response_type": "code",
        "scope": GOOGLE_OAUTH_SCOPES,
        "access_type": "offline",
        "include_granted_scopes": "true",
        "prompt": "consent",
        "state": state,
        "code_challenge": challenge,
        "code_challenge_method": "S256",
    }
    auth_url = GOOGLE_AUTH_URL + "?" + urlencode(params)
    with _oauth_lock:
        if _oauth_pending:
            _oauth_pending["cancelled"] = True
        _oauth_pending = pending
        _oauth_last_error = ""
    threading.Thread(target=_oauth_flow_worker, args=(server, pending, cfg), daemon=True, name="gun-oauth").start()
    opened = False
    try:
        opened = bool(webbrowser.open(auth_url))
    except Exception:
        opened = False
    return {"ok": True, "auth_url": auth_url, "redirect_uri": redirect_uri, "opened": opened}


def logout_google_account():
    global _oauth_pending, _oauth_last_error
    with _oauth_lock:
        if _oauth_pending:
            _oauth_pending["cancelled"] = True
        _oauth_last_error = ""
    path = oauth_token_path()
    removed = False
    try:
        if os.path.isfile(path):
            os.remove(path)
            removed = True
    except OSError as exc:
        raise ValueError("Não foi possível remover o token OAuth: %s" % exc)
    return {"ok": True, "removed": removed, "status": account_status()}


def _refresh_google_access_token(tok, cfg):
    refresh = tok.get("refresh_token")
    if not refresh:
        raise ValueError("Sessão Google expirada; entre novamente.")
    if not cfg["configured"]:
        raise ValueError("Login Google não configurado.")
    data = {
        "client_id": cfg["client_id"],
        "refresh_token": refresh,
        "grant_type": "refresh_token",
    }
    if cfg.get("client_secret"):
        data["client_secret"] = cfg["client_secret"]
    try:
        resp = requests.post(GOOGLE_TOKEN_URL, data=data, headers={"Accept": "application/json"}, timeout=20)
    except requests.RequestException as exc:
        raise ValueError("Falha de rede ao renovar o login Google: %s" % exc)
    try:
        body = resp.json()
    except ValueError:
        body = {}
    if resp.status_code != 200 or not isinstance(body, dict) or not body.get("access_token"):
        err = ""
        if isinstance(body, dict):
            err = body.get("error_description") or body.get("error") or ""
        raise ValueError("Falha ao renovar o login Google: %s" % (err or ("HTTP %s" % resp.status_code)))
    tok["access_token"] = str(body.get("access_token") or "")
    try:
        expires_in = int(body.get("expires_in") or 3600)
    except (TypeError, ValueError):
        expires_in = 3600
    tok["expires_at"] = time.time() + expires_in
    if body.get("refresh_token"):
        tok["refresh_token"] = str(body["refresh_token"])
    if body.get("scope"):
        tok["scope"] = str(body["scope"])
    _save_oauth_tokens(tok)
    return tok


def _google_api_get(endpoint, params, tok=None, retry=True):
    cfg = google_oauth_config()
    tok = tok if tok is not None else _load_oauth_tokens()
    if not (tok.get("access_token") or tok.get("refresh_token")):
        raise ValueError("Conta Google não conectada.")
    access = str(tok.get("access_token") or "")
    try:
        expires_at = float(tok.get("expires_at") or 0)
    except (TypeError, ValueError):
        expires_at = 0
    if not access or time.time() >= expires_at - 60:
        if tok.get("refresh_token"):
            tok = _refresh_google_access_token(tok, cfg)
            access = str(tok.get("access_token") or "")
        elif not access:
            raise ValueError("Sessão Google expirada; entre novamente.")
    try:
        resp = requests.get(
            YOUTUBE_API_BASE + endpoint,
            params=params,
            headers={"Authorization": "Bearer " + access, "Accept": "application/json"},
            timeout=HTTP_TIMEOUT,
        )
    except requests.RequestException as exc:
        raise ValueError("Falha de rede ao consultar a YouTube API: %s" % exc)
    if resp.status_code == 401 and retry and tok.get("refresh_token"):
        tok = _refresh_google_access_token(tok, cfg)
        return _google_api_get(endpoint, params, tok, retry=False)
    try:
        body = resp.json()
    except ValueError:
        body = {}
    if resp.status_code != 200:
        err = ""
        if isinstance(body, dict):
            e = body.get("error")
            if isinstance(e, dict):
                err = str(e.get("message") or "")
            elif isinstance(e, str):
                err = e
        raise ValueError("YouTube API: %s" % (err or ("HTTP %s" % resp.status_code)))
    return body if isinstance(body, dict) else {}


def _yt_thumbnail_url(snippet):
    thumbs = snippet.get("thumbnails") if isinstance(snippet, dict) else None
    if not isinstance(thumbs, dict):
        return ""
    for key in ("high", "medium", "default", "standard", "maxres"):
        item = thumbs.get(key)
        if isinstance(item, dict) and item.get("url"):
            return str(item["url"])
    return ""


def _iso8601_duration_text(text):
    m = re.match(r"^PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?$", str(text or ""))
    if not m:
        return ""
    hours = int(m.group(1) or 0)
    minutes = int(m.group(2) or 0)
    seconds = int(m.group(3) or 0)
    if hours:
        return "%d:%02d:%02d" % (hours, minutes, seconds)
    return "%d:%02d" % (minutes, seconds)


SPECIAL_PLAYLIST_TITLES = {
    "músicas curtidas",
    "musicas curtidas",
    "liked music",
    "liked videos",
    "curtidas",
    "videos curtidos",
    "vídeos curtidos",
}


def special_playlist_note(playlist_id, title=""):
    pid = str(playlist_id or "").strip()
    norm = str(title or "").strip().lower()
    if pid.upper().startswith(("LL", "LM")) or norm in SPECIAL_PLAYLIST_TITLES or re.match(
        r"^(mix|mistura|r[aá]dio|radio|supermix|my supermix|meu supermix)\b", norm
    ):
        return (
            "Playlist especial do YouTube Music (Músicas curtidas/mixes) não é exposta "
            "pela YouTube Data API v3."
        )
    return ""


def list_account_playlists():
    items = []
    page_token = ""
    for _ in range(4):
        params = {"part": "snippet,contentDetails", "mine": "true", "maxResults": "50"}
        if page_token:
            params["pageToken"] = page_token
        data = _google_api_get("/playlists", params)
        raw_items = data.get("items") if isinstance(data.get("items"), list) else []
        for raw in raw_items:
            if not isinstance(raw, dict):
                continue
            pid = str(raw.get("id") or "")
            if not pid:
                continue
            sn = raw.get("snippet") if isinstance(raw.get("snippet"), dict) else {}
            cd = raw.get("contentDetails") if isinstance(raw.get("contentDetails"), dict) else {}
            try:
                count = int(cd.get("itemCount") or 0)
            except (TypeError, ValueError):
                count = 0
            subtitle = ("%d faixas" % count) if count else "Playlist da conta Google"
            title = str(sn.get("title") or "Playlist")
            note = special_playlist_note(pid, title)
            item = {
                "id": pid,
                "kind": "playlist",
                "source": "google",
                "subtype": "playlist",
                "title": title,
                "subtitle": subtitle,
                "thumb": _yt_thumbnail_url(sn),
                "itemCount": count,
            }
            if note:
                item["special"] = True
                item["specialNote"] = note
            items.append(item)
        page_token = str(data.get("nextPageToken") or "")
        if not page_token:
            break
    return items


def get_account_playlist(playlist_id):
    playlist_id = str(playlist_id or "")
    if not re.match(r"^[A-Za-z0-9_-]{2,80}$", playlist_id):
        raise ValueError("Playlist inválida.")
    early_note = special_playlist_note(playlist_id, "")
    if early_note:
        raise ValueError(early_note)
    try:
        meta_data = _google_api_get("/playlists", {"part": "snippet,contentDetails", "id": playlist_id, "maxResults": "1"})
    except ValueError as exc:
        if special_playlist_note(playlist_id, ""):
            raise ValueError(special_playlist_note(playlist_id, ""))
        raise exc
    meta_items = meta_data.get("items") if isinstance(meta_data.get("items"), list) else []
    if not meta_items:
        raise ValueError("Playlist não encontrada na conta Google.")
    meta = meta_items[0] if isinstance(meta_items[0], dict) else {}
    meta_sn = meta.get("snippet") if isinstance(meta.get("snippet"), dict) else {}
    playlist_title = str(meta_sn.get("title") or "Playlist")
    special_note = special_playlist_note(playlist_id, playlist_title)
    if special_note:
        raise ValueError(special_note)
    tracks = []
    page_token = ""
    for _ in range(6):
        params = {"part": "snippet,contentDetails", "playlistId": playlist_id, "maxResults": "50"}
        if page_token:
            params["pageToken"] = page_token
        data = _google_api_get("/playlistItems", params)
        raw_items = data.get("items") if isinstance(data.get("items"), list) else []
        for raw in raw_items:
            if not isinstance(raw, dict):
                continue
            sn = raw.get("snippet") if isinstance(raw.get("snippet"), dict) else {}
            cd = raw.get("contentDetails") if isinstance(raw.get("contentDetails"), dict) else {}
            rid = sn.get("resourceId") if isinstance(sn.get("resourceId"), dict) else {}
            video_id = str(rid.get("videoId") or cd.get("videoId") or "")
            title = str(sn.get("title") or "")
            if not video_id or title in ("Private video", "Deleted video"):
                continue
            tracks.append({
                "id": video_id,
                "title": title or video_id,
                "artist": str(sn.get("videoOwnerChannelTitle") or sn.get("channelTitle") or ""),
                "album": playlist_title,
                "duration": "",
                "thumb": _yt_thumbnail_url(sn),
            })
        page_token = str(data.get("nextPageToken") or "")
        if not page_token or len(tracks) >= 300:
            break
    if tracks:
        ids = [t["id"] for t in tracks[:200]]
        durations = {}
        for start in range(0, len(ids), 50):
            chunk = ids[start:start + 50]
            try:
                vdata = _google_api_get("/videos", {"part": "contentDetails", "id": ",".join(chunk), "maxResults": "50"})
                for v in (vdata.get("items") if isinstance(vdata.get("items"), list) else []):
                    if not isinstance(v, dict):
                        continue
                    cdet = v.get("contentDetails") if isinstance(v.get("contentDetails"), dict) else {}
                    durations[str(v.get("id") or "")] = _iso8601_duration_text(cdet.get("duration"))
            except ValueError:
                pass
        for track in tracks:
            track["duration"] = durations.get(track["id"], "")
    return {
        "kind": "playlist",
        "id": playlist_id,
        "source": "google",
        "title": playlist_title,
        "subtitle": str(meta_sn.get("channelTitle") or "Conta Google"),
        "thumb": _yt_thumbnail_url(meta_sn),
        "description": str(meta_sn.get("description") or ""),
        "tracks": tracks,
        "sections": [],
    }


def allowed_url(url):
    if not url or not url.startswith("https://"):
        return False
    try:
        host = urlsplit(url).hostname or ""
    except ValueError:
        return False
    return host == "googlevideo.com" or host.endswith(".googlevideo.com")


def parse_range(hdr):
    if not hdr:
        return None
    trimmed = hdr.strip()
    if not trimmed.startswith("bytes="):
        return None
    rest = trimmed.split("=", 1)[1]
    spec = rest.split(",", 1)[0]
    if "-" not in spec:
        return None
    start_s, end_s = spec.split("-", 1)
    start_s = start_s.strip()
    end_s = end_s.strip()
    try:
        start = int(start_s)
    except ValueError:
        return None
    end = None
    if end_s != "":
        try:
            end = int(end_s)
        except ValueError:
            end = None
    return (start, end)


def url_works(url):
    try:
        resp = requests.get(
            url,
            headers={"range": "bytes=0-1023", "user-agent": UA_DESKTOP},
            timeout=proxy_timeout(),
            stream=True,
        )
        try:
            ok = 200 <= resp.status_code < 300
            if ok:
                chunk = next(resp.iter_content(chunk_size=1024), b"")
                return len(chunk) > 0
            return False
        finally:
            resp.close()
    except requests.RequestException:
        return False


def proxy_timeout():
    return PROXY_TIMEOUT


def fetch_visitor():
    cookie = cookie_header()
    headers = {
        "user-agent": UA_SAFARI,
        "accept-language": "pt-BR,pt;q=0.9",
    }
    if cookie:
        headers["cookie"] = cookie
    try:
        resp = requests.get(HOME_URL, headers=headers, timeout=HTTP_TIMEOUT)
    except requests.RequestException:
        return None
    if resp.status_code != 200:
        return None
    marker = '"visitorData":"'
    idx = resp.text.find(marker)
    if idx < 0:
        return None
    start = idx + len(marker)
    end = resp.text.find('"', start)
    if end <= start:
        return None
    return resp.text[start:end] or None


def best_audio(arr):
    best = ""
    best_rate = -1
    for item in arr:
        if not isinstance(item, dict):
            continue
        mime = string_field(item, "mimeType")
        if not mime or "audio" not in mime:
            continue
        url = string_field(item, "url")
        if not url:
            continue
        rate = item.get("bitrate")
        try:
            rate = int(rate)
        except (TypeError, ValueError):
            rate = 0
        if rate > best_rate:
            best = url
            best_rate = rate
    return best or None


def parse_player(raw):
    try:
        root = json.loads(raw)
    except (ValueError, TypeError):
        return None
    arr = dig(root, ["streamingData", "adaptiveFormats"])
    if not isinstance(arr, list):
        return None
    return best_audio(arr)


def direct_url(video_id, visitor):
    body = {
        "context": {
            "client": {
                "clientName": "VISIONOS",
                "clientVersion": visionos_client_version(),
                "deviceMake": "Apple",
                "deviceModel": "RealityDevice17,1",
                "userAgent": UA_SAFARI,
                "osName": "visionOS",
                "osVersion": "26.5.23O471",
                "hl": "pt-BR",
                "gl": "BR",
                "visitorData": visitor,
            }
        },
        "videoId": video_id,
        "contentCheckOk": True,
        "racyCheckOk": True,
    }
    cookie = cookie_header()
    headers = {
        "content-type": "application/json",
        "user-agent": UA_SAFARI,
        "origin": MUSIC_ORIGIN,
        "referer": MUSIC_ORIGIN + "/",
    }
    if cookie:
        headers["cookie"] = cookie
    try:
        resp = requests.post(PLAYER_URL, json=body, headers=headers, timeout=HTTP_TIMEOUT)
    except requests.RequestException:
        return None
    if resp.status_code != 200:
        return None
    return parse_player(resp.text)


def _resolve_ytdlp_once(video_id, cookie_path, temp_path, browser):
    import yt_dlp  # imported lazily so opening the UI/search does not need it

    opts = {
        "format": "bestaudio/best",
        "noplaylist": True,
        "quiet": True,
        "no_warnings": True,
        "skip_download": True,
        "socket_timeout": HTTP_TIMEOUT,
    }
    use_cookie_file = bool(cookie_path)
    if use_cookie_file:
        os.makedirs(os.path.dirname(temp_path), exist_ok=True)
        shutil.copyfile(cookie_path, temp_path)
        opts["cookiefile"] = temp_path
    elif browser:
        parts = browser.split(":")
        profile = parts[1] if len(parts) > 1 and parts[1] else None
        opts["cookiesfrombrowser"] = (parts[0], profile, None, None)
    with yt_dlp.YoutubeDL(opts) as ydl:
        info = ydl.extract_info(watch_url(video_id), download=False)
    if not isinstance(info, dict):
        return None
    url = info.get("url")
    if isinstance(url, str) and url:
        return url
    formats = info.get("requested_formats")
    if isinstance(formats, list):
        for fmt in formats:
            if isinstance(fmt, dict) and isinstance(fmt.get("url"), str):
                return fmt["url"]
    return None


def resolve_ytdlp(video_id):
    cookie_path = cookies_path()
    browser = cookies_from_browser()
    temp_path = os.path.join(tempfile.gettempdir(), "gun-ytdlp-cookies.txt")
    last_err = "yt-dlp failed"
    for _ in range(4):
        try:
            candidate = _resolve_ytdlp_once(video_id, cookie_path, temp_path, browser)
        except Exception as exc:  # yt-dlp raises DownloadError / many extractor errors
            last_err = str(exc).strip() or "yt-dlp failed"
            continue
        if candidate:
            if allowed_url(candidate) and url_works(candidate):
                return candidate
            last_err = "audio url rejected by CDN"
    raise AudioError(last_err)


def resolve(video_id, known_visitor=None):
    has_cookies = cookie_header() != ""
    visitor = known_visitor or ""
    done = False
    url = ""
    source = ""
    last_err = "resolver failed"
    # Diagnostic override: GUN_RESOLVER=ytdlp skips InnerTube and exercises the
    # bundled yt-dlp fallback directly.
    prefer_ytdlp = os.environ.get("GUN_RESOLVER", "").strip().lower() in ("ytdlp", "yt-dlp")
    if not prefer_ytdlp:
        if visitor:
            u = direct_url(video_id, visitor)
            if u is not None:
                if allowed_url(u):
                    url, source, done = u, "innertube", True
                else:
                    last_err = "audio url rejected"
            else:
                last_err = "innertube empty"
        if not done:
            v = fetch_visitor()
            if v:
                visitor = v
                u = direct_url(video_id, v)
                if u is not None:
                    if allowed_url(u):
                        url, source, done = u, "innertube", True
                    else:
                        last_err = "audio url rejected"
                else:
                    last_err = "innertube empty"
            else:
                last_err = "visitor unavailable"
    if not done:
        try:
            u = resolve_ytdlp(video_id)
            url, source, done = u, "yt-dlp", True
        except AudioError as exc:
            last_err = str(exc)
    if done:
        return {"url": url, "visitor": visitor, "source": source, "cookies": has_cookies}
    raise AudioError(last_err)


def stream_audio(handler, url, range_header):
    """Proxy an allowed googlevideo URL as a pass-through stream.

    Writes upstream chunks as they arrive, but always forwards a *closed*
    Range capped at MAX_AUDIO_CHUNK: googlevideo rejects open-ended ranges
    (``bytes=N-``) and huge ranges with 403 on some URLs. Chromium then
    requests the next 1 MiB chunk only as it needs it.
    """
    if not allowed_url(url):
        handler._send(400, b"invalid audio url", "text/plain; charset=utf-8")
        return
    started = time.monotonic_ns()
    headers = {"user-agent": UA_DESKTOP}
    parsed_range = parse_range(range_header)
    if parsed_range is not None:
        start, end = parsed_range
        if end is None or end - start + 1 > MAX_AUDIO_CHUNK:
            end = start + MAX_AUDIO_CHUNK - 1
        headers["range"] = "bytes=%d-%d" % (start, end)
    try:
        resp = requests.get(url, headers=headers, timeout=PROXY_TIMEOUT, stream=True)
    except requests.RequestException:
        handler._send(502, b"upstream_failed", "text/plain; charset=utf-8")
        return
    try:
        dur_us = (time.monotonic_ns() - started) // 1000
        ct = resp.headers.get("content-type") or "application/octet-stream"
        handler.send_response(resp.status_code)
        handler.send_header("Content-Type", ct)
        length = resp.headers.get("content-length")
        if length:
            handler.send_header("Content-Length", length)
        cr = resp.headers.get("content-range")
        if cr:
            handler.send_header("content-range", cr)
        handler.send_header("accept-ranges", "bytes")
        handler.send_header("cache-control", "private, max-age=3600")
        handler.send_header("server-timing", "gun_proxy;dur=%d" % (dur_us // 1000))
        handler.send_header("x-gun-proxy-us", str(dur_us))
        handler.send_header("Connection", "close")
        cookie_token = getattr(handler, "_lan_set_cookie", "")
        if cookie_token:
            handler._lan_set_cookie = ""
            handler.send_header(
                "Set-Cookie",
                "gun_lan=%s; Path=/; HttpOnly; SameSite=Lax; Max-Age=604800" % cookie_token,
            )
        handler.end_headers()
        if handler.command != "HEAD":
            for chunk in resp.iter_content(chunk_size=65536):
                if chunk:
                    handler.wfile.write(chunk)
                    handler.wfile.flush()
    except (BrokenPipeError, ConnectionAbortedError, ConnectionResetError, OSError, requests.RequestException):
        pass
    finally:
        try:
            resp.close()
        except Exception:
            pass
        handler.close_connection = True


def fetch_thumb(url):
    if not url or not url.startswith("https://"):
        return 400, "text/plain; charset=utf-8", {}, b"invalid image url"
    try:
        host = urlsplit(url).hostname or ""
    except ValueError:
        return 400, "text/plain; charset=utf-8", {}, b"invalid image url"
    if not (host.endswith(".ytimg.com") or host.endswith(".googleusercontent.com") or host.endswith(".ggpht.com")):
        return 400, "text/plain; charset=utf-8", {}, b"invalid image url"
    try:
        resp = requests.get(url, headers={"user-agent": UA_DESKTOP}, timeout=HTTP_TIMEOUT)
    except requests.RequestException:
        return 502, "text/plain; charset=utf-8", {}, b"image_failed"
    if resp.status_code == 200:
        ct = resp.headers.get("content-type") or "image/jpeg"
        return 200, ct, {"cache-control": "private, max-age=86400"}, resp.content
    return resp.status_code, "text/plain; charset=utf-8", {}, b"upstream image failed"


# ---------------------------------------------------------------------------
# HTTP server
# ---------------------------------------------------------------------------

def web_root():
    bundle = getattr(sys, "_MEIPASS", None)
    if bundle:
        candidate = Path(bundle) / "web"
        if candidate.is_dir():
            return candidate
    return Path(__file__).resolve().parent / "web"


class GunHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    server_version = "gUn/1.0"

    def log_message(self, fmt, *args):
        if os.environ.get("GUN_DEBUG"):
            sys.stderr.write("[gUn] " + (fmt % args) + "\n")

    def _send(self, status, body, content_type="application/json; charset=utf-8", headers=None):
        if isinstance(body, str):
            body = body.encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        for key, value in (headers or {}).items():
            self.send_header(key, value)
        cookie_token = getattr(self, "_lan_set_cookie", "")
        if cookie_token:
            self._lan_set_cookie = ""
            self.send_header(
                "Set-Cookie",
                "gun_lan=%s; Path=/; HttpOnly; SameSite=Lax; Max-Age=604800" % cookie_token,
            )
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def _json(self, status, payload, headers=None):
        self._send(status, json.dumps(payload, ensure_ascii=False), "application/json; charset=utf-8", headers)

    def _check_lan_auth(self):
        token = getattr(self.server, "lan_token", "") or ""
        if not token:
            return True
        split = urlsplit(self.path)
        query = parse_qs(split.query, keep_blank_values=True)
        query_token = (query.get("t") or [""])[0]
        cookie_token = ""
        cookie = self.headers.get("Cookie") or ""
        for part in cookie.split(";"):
            name, sep, value = part.strip().partition("=")
            if sep and name == "gun_lan":
                cookie_token = value.strip()
                break
        if query_token and secrets.compare_digest(query_token, token):
            if re.fullmatch(r"[A-Za-z0-9._~-]+", token):
                self._lan_set_cookie = token
            return True
        if cookie_token and secrets.compare_digest(cookie_token, token):
            return True
        if split.path.startswith("/api/"):
            self._json(
                401,
                {"error": "unauthorized", "message": "Token LAN necessário (?t=...)."},
                {"cache-control": "no-store"},
            )
        else:
            self._send(
                401,
                "Acesso restrito: abra a URL com ?t=<token>.".encode("utf-8"),
                "text/plain; charset=utf-8",
            )
        return False

    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        try:
            self._lan_set_cookie = ""
            if not self._check_lan_auth():
                return
            self._route()
        except Exception as exc:  # keep the UI alive; log stack for debugging
            if os.environ.get("GUN_DEBUG"):
                traceback.print_exc()
            try:
                self._json(500, {"error": "internal_error", "message": str(exc)})
            except Exception:
                pass

    def _read_json_body(self):
        try:
            length = int(self.headers.get("Content-Length", "0") or "0")
        except ValueError:
            raise ValueError("Content-Length inválido.")
        if length <= 0:
            return {}
        if length > REQUEST_MAX_BYTES + 65536:
            raise ValueError("Corpo grande demais.")
        raw = self.rfile.read(length)
        try:
            data = json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, ValueError):
            raise ValueError("JSON inválido.")
        if not isinstance(data, dict):
            raise ValueError("JSON deve ser um objeto.")
        return data

    def do_POST(self):
        path = urlsplit(self.path).path
        no_store = {"cache-control": "no-store"}
        try:
            self._lan_set_cookie = ""
            if not self._check_lan_auth():
                return
            if path == "/api/account/login":
                res = start_google_login()
                res["status"] = account_status()
                self._json(200, res, no_store)
                return
            if path == "/api/account/logout":
                self._json(200, logout_google_account(), no_store)
                return
            self._json(404, {"error": "not_found"})
        except ValueError as exc:
            self._json(400, {"ok": False, "error": str(exc)}, no_store)
        except Exception as exc:
            if os.environ.get("GUN_DEBUG"):
                traceback.print_exc()
            self._json(500, {"ok": False, "error": "account_failed", "message": str(exc)}, no_store)

    def _route(self):
        split = urlsplit(self.path)
        path = split.path
        query = parse_qs(split.query, keep_blank_values=True)

        if path == "/api/update":
            self._json(200, check_for_update(), {"cache-control": "no-store"})
            return

        if path == "/api/system/cursor":
            self._json(200, system_cursor_size(), {"cache-control": "no-store"})
            return

        if path in ("/api/account", "/api/account/status"):
            self._json(200, account_status(), {"cache-control": "no-store"})
            return

        if path == "/api/account/playlists":
            try:
                self._json(200, list_account_playlists(), {"cache-control": "no-store"})
            except ValueError as exc:
                self._json(401 if "não conectada" in str(exc) else 400, {"error": str(exc)}, {"cache-control": "no-store"})
            return

        if path.startswith("/api/account/playlists/"):
            pid = unquote(path[len("/api/account/playlists/"):])
            try:
                self._json(200, get_account_playlist(pid), {"cache-control": "no-store"})
            except ValueError as exc:
                self._json(401 if "não conectada" in str(exc) else 400, {"error": str(exc)}, {"cache-control": "no-store"})
            return

        if path in ("/", "/index.html"):
            index = web_root() / "index.html"
            if not index.is_file():
                self._send(500, "index.html not found", "text/plain; charset=utf-8")
                return
            self._send(200, index.read_bytes(), "text/html; charset=utf-8", {"cache-control": "no-cache"})
            return

        if path in ("/favicon.ico", "/icon.png", "/icon.svg", "/brand-gun.png", "/brand-wm.png", "/cursor-arrow.svg"):
            name = path.lstrip("/")
            asset = web_root() / name
            if not asset.is_file():
                self._json(404, {"error": "not_found"})
                return
            ctype = {
                ".ico": "image/x-icon",
                ".png": "image/png",
                ".svg": "image/svg+xml",
            }.get(asset.suffix.lower(), "application/octet-stream")
            self._send(200, asset.read_bytes(), ctype, {"cache-control": "public, max-age=86400"})
            return

        if path.startswith("/api/search/"):
            q = unquote(path[len("/api/search/"):])
            try:
                self._json(200, search(q))
            except Exception:
                self._json(502, {"error": "search_failed"})
            return

        if path.startswith("/api/library/"):
            rest = path[len("/api/library/"):]
            if "/" not in rest:
                self._json(404, {"error": "not_found"})
                return
            filter_raw, q_raw = rest.split("/", 1)
            filter_name = unquote(filter_raw)
            q = unquote(q_raw)
            ct = (query.get("ct") or query.get("continuation") or [""])[0]
            paged = "paged" in query or "ct" in query or "continuation" in query
            try:
                if paged:
                    page = search_library_page(q, filter_name, ct or None)
                    self._json(200, page, {"cache-control": "no-store"})
                else:
                    page = search_library_page(q, filter_name)
                    headers = {"cache-control": "no-store"}
                    if page.get("next"):
                        headers["x-gun-next-token"] = page["next"]
                    self._json(200, page.get("items", []), headers)
            except Exception:
                self._json(502, {"error": "library_failed"})
            return

        if path.startswith("/api/browse/"):
            rest = path[len("/api/browse/"):]
            if "/" not in rest:
                self._json(404, {"error": "not_found"})
                return
            kind_raw, id_raw = rest.split("/", 1)
            kind, page_id = unquote(kind_raw), unquote(id_raw)
            ct = (query.get("ct") or query.get("continuation") or [""])[0]
            ik = (query.get("ik") or query.get("kind") or [""])[0]
            try:
                if ct:
                    self._json(200, browse_continuation(kind, ct, ik or None), {"cache-control": "no-store"})
                else:
                    self._json(200, browse(kind, page_id), {"cache-control": "no-store"})
            except Exception:
                self._json(502, {"error": "browse_failed"})
            return

        if path.startswith("/api/stream/"):
            video_id = unquote(path[len("/api/stream/"):])
            visitor = query.get("v", [None])[0]
            started = time.monotonic_ns()
            try:
                res = resolve(video_id, visitor or None)
            except AudioError as exc:
                self._send(502, str(exc), "text/plain; charset=utf-8", {"connection": "close"})
                return
            except Exception:
                self._send(502, "stream_failed", "text/plain; charset=utf-8", {"connection": "close"})
                return
            dur_ms = (time.monotonic_ns() - started) // 1_000_000
            self._json(200, res, {"connection": "close", "server-timing": "gun_resolve;dur=%d" % dur_ms})
            return

        if path.startswith("/api/audio/"):
            url = query.get("u", [None])[0]
            stream_audio(self, url or "", self.headers.get("Range"))
            return

        if path == "/api/thumb":
            url = query.get("u", [None])[0]
            status, ct, headers, body = fetch_thumb(url or "")
            self._send(status, body, ct, headers)
            return

        self._json(404, {"error": "not_found"})


class GunServer(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True
    request_queue_size = 64
    lan_token = ""


def make_server(host="127.0.0.1", port=0, lan_token=None):
    server = GunServer((host, port), GunHandler)
    server.lan_token = lan_token or ""
    return server


def main(argv=None):
    parser = argparse.ArgumentParser(description="gUn backend (dev/web server)")
    parser.add_argument("--host", default=None)
    parser.add_argument("--port", type=int, default=8787)
    parser.add_argument("--lan", action="store_true", help="escuta em 0.0.0.0 e exige token (?t= ou cookie)")
    parser.add_argument("--token", default="", help="token do modo LAN (padrão: GUN_LAN_TOKEN ou gerado)")
    args = parser.parse_args(argv)
    host = args.host or ("0.0.0.0" if args.lan else "127.0.0.1")
    token = ""
    if args.lan:
        token = (args.token or os.environ.get("GUN_LAN_TOKEN", "")).strip() or secrets.token_urlsafe(24)
    httpd = make_server(host, args.port, lan_token=token or None)
    bound_host, port = httpd.server_address[:2]
    if token:
        print("gUn backend (LAN) listening on http://%s:%d/?t=%s" % (bound_host, port, token), flush=True)
        print("  Token: %s" % token, flush=True)
        for lan_url in lan_urls(port):
            print("  LAN: %s?t=%s" % (lan_url, token), flush=True)
    else:
        print("gUn backend listening on http://%s:%d" % (host, port), flush=True)
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        httpd.server_close()


if __name__ == "__main__":
    main()
