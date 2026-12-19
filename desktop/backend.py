"""Windows/desktop backend for gUn.

Python port of the Ship backend (apps/gUn/g-un.sexp): YouTube Music search,
library/browse metadata, direct audio stream resolution and same-origin media
proxies. Uses only requests + yt-dlp at runtime.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import sys
import tempfile
import threading
import time
import traceback
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, unquote, urlsplit

import requests

MUSIC_ORIGIN = "https://music.youtube.com"
SEARCH_URL = MUSIC_ORIGIN + "/youtubei/v1/search?prettyPrint=false"
BROWSE_URL = MUSIC_ORIGIN + "/youtubei/v1/browse?prettyPrint=false"
PLAYER_URL = MUSIC_ORIGIN + "/youtubei/v1/player?prettyPrint=false"
HOME_URL = MUSIC_ORIGIN + "/"

SEARCH_CLIENT = {
    "clientName": "WEB_REMIX",
    "clientVersion": "1.20241125.01.00",
    "hl": "pt-BR",
    "gl": "BR",
}
SEARCH_CONTEXT = {"client": SEARCH_CLIENT}

UA_DESKTOP = "Mozilla/5.0"
UA_SAFARI = (
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 "
    "(KHTML, like Gecko) Version/26.0 Safari/605.1.15"
)

FILTER_PARAMS = {
    "artists": "EgWKAQIgAWoMEA4QChADEAQQCRAF",
    "albums": "EgWKAQIYAWoMEA4QChADEAQQCRAF",
    "playlists": "EgWKAQIoAWoMEA4QChADEAQQCRAF",
}
DEFAULT_FILTER_PARAMS = "EgWKAQIIAWoMEA4QChADEAQQCRAF"

HTTP_TIMEOUT = 25
PROXY_TIMEOUT = 30
MAX_PROXY_CHUNK = 262144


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


def _search_payload(query, params=None):
    payload = {"context": SEARCH_CONTEXT, "query": query}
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
    elif filter_name == "albums":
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


def parse_library_raw(raw, filter_name):
    try:
        root = json.loads(raw)
    except (ValueError, TypeError):
        return []
    out = []
    for item in first_shelf_items(root):
        inner = item.get("musicResponsiveListItemRenderer") if isinstance(item, dict) else None
        if not isinstance(inner, dict):
            continue
        parsed = parse_song_item(inner) if filter_name == "songs" else parse_collection_item(inner, filter_name)
        if parsed is not None:
            out.append(parsed)
    return out


def search_library(q, filter_name):
    try:
        resp = _post_innertube(SEARCH_URL, _search_payload(q, filter_params(filter_name)))
    except requests.RequestException:
        return []
    if resp.status_code != 200:
        return []
    return parse_library_raw(resp.text, filter_name)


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


def collect_browse_tracks(sections, kind, album_artist):
    out = []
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
    return out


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
    return {"title": title, "kind": plural_kind(k), "items": items}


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
    payload = {"context": SEARCH_CONTEXT, "browseId": browse_id, "params": params}
    try:
        resp = _post_innertube(BROWSE_URL, payload)
    except requests.RequestException:
        return ""
    return resp.text if resp.status_code == 200 else ""


def fetch_top_songs_items(playlist_id):
    try:
        root = json.loads(fetch_browse_raw(playlist_id, ""))
    except (ValueError, TypeError):
        return []
    secs = dig(root, [
        "contents", "twoColumnBrowseResultsRenderer", "secondaryContents",
        "sectionListRenderer", "contents",
    ])
    if not isinstance(secs, list):
        return []
    out = []
    for section in secs:
        if not isinstance(section, dict):
            continue
        for key in ("musicPlaylistShelfRenderer", "musicShelfRenderer"):
            shelf = section.get(key)
            if isinstance(shelf, dict):
                for item in _shelf_items(shelf):
                    inner = item.get("musicResponsiveListItemRenderer") if isinstance(item, dict) else None
                    if isinstance(inner, dict):
                        it = parse_top_song_item(inner)
                        if it is not None:
                            out.append(it)
    return out


def parse_discography_raw(raw, default_kind):
    try:
        root = json.loads(raw)
    except (ValueError, TypeError):
        return []
    tabs = dig(root, ["contents", "singleColumnBrowseResultsRenderer", "tabs"])
    if not isinstance(tabs, list) or len(tabs) == 0:
        return []
    sections = dig(tabs[0], ["tabRenderer", "content", "sectionListRenderer", "contents"])
    if not isinstance(sections, list):
        return []
    out = []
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
        shelf = section.get("musicShelfRenderer")
        if isinstance(shelf, dict):
            for item in _shelf_items(shelf):
                inner = item.get("musicTwoRowItemRenderer") if isinstance(item, dict) else None
                if isinstance(inner, dict):
                    it = parse_two_row_item(inner, default_kind)
                    if it is not None:
                        out.append(it)
    return out


def artist_sections(root, sections, artist_id):
    out = []
    pid = shelf_playlist_id(sections)
    if pid is not None:
        fetched = fetch_top_songs_items(pid)
        top_items = fetched if len(fetched) > 0 else shelf_song_items(sections)
    else:
        top_items = shelf_song_items(sections)
    if len(top_items) > 0:
        out.append({"title": "Top músicas", "kind": "songs", "items": top_items})
    alb_items = parse_discography_raw(
        fetch_browse_raw("MPAD" + artist_id, "ggMIegYIARoCAQI%3D"), "album"
    )
    single_items = parse_discography_raw(
        fetch_browse_raw("MPAD" + artist_id, "ggMIegYIAhoCAQI%3D"), "album"
    )
    if len(alb_items) > 0:
        out.append({"title": "Álbuns", "kind": "albums", "items": alb_items})
    if len(single_items) > 0:
        out.append({"title": "Singles e EPs", "kind": "albums", "items": single_items})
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
    tracks = collect_browse_tracks(sections, kind, album_artist)
    extra = artist_sections(root, sections_raw, page_id) if kind == "artist" else []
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
    }


def browse(kind, page_id):
    payload = {"context": SEARCH_CONTEXT, "browseId": page_id}
    try:
        resp = _post_innertube(BROWSE_URL, payload)
    except requests.RequestException:
        return parse_browse_raw("", kind, page_id)
    if resp.status_code != 200:
        return parse_browse_raw("", kind, page_id)
    return parse_browse_raw(resp.text, kind, page_id)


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


ACCOUNT_COOKIE_MAX_BYTES = 2 * 1024 * 1024


def _cookie_host_allowed(domain):
    host = (domain or "").strip().lower().lstrip(".")
    return (
        host == "youtube.com"
        or host.endswith(".youtube.com")
        or host == "google.com"
        or host.endswith(".google.com")
    )


def _account_paths():
    home = os.environ.get("HOME") or str(Path.home())
    appdata = os.environ.get("APPDATA", "")
    paths = []
    if appdata:
        paths.append(os.path.join(appdata, "gUn", "cookies.txt"))
    if home:
        paths.append(os.path.join(home, ".config", "gun", "cookies.txt"))
    return paths


def account_store_path():
    """Path managed by the desktop UI (GUN_COOKIES env is never overwritten)."""
    if os.environ.get("GUN_COOKIES", "").strip():
        return ""
    return _account_paths()[0] if _account_paths() else ""


def account_status():
    configured = os.environ.get("GUN_COOKIES", "").strip()
    path = cookies_path()
    count = len([part for part in cookie_header().split("; ") if part])
    source = "none"
    if path:
        if configured and os.path.abspath(os.path.expanduser(configured)) == os.path.abspath(path):
            source = "env"
        else:
            source = "file"
    browser = cookies_from_browser()
    return {
        "mode": "cookies" if count else "anonymous",
        "connected": count > 0,
        "cookie_count": count,
        "source": source,
        "path": path,
        "store_path": account_store_path(),
        "env_configured": bool(configured),
        "browser_fallback": browser,
    }


def _clean_account_cookie_text(text):
    if not isinstance(text, str):
        raise ValueError("Arquivo de cookies inválido.")
    if len(text.encode("utf-8")) > ACCOUNT_COOKIE_MAX_BYTES:
        raise ValueError("Arquivo de cookies muito grande (máximo 2 MB).")
    kept = []
    for raw_line in text.splitlines():
        raw = raw_line.rstrip("\r\n")
        trimmed = raw.strip()
        if not trimmed or trimmed.startswith("#"):
            if trimmed.startswith("#HttpOnly_"):
                pass
            else:
                continue
        clean = raw[len("#HttpOnly_"):] if raw.startswith("#HttpOnly_") else raw
        fields = clean.split("\t")
        if len(fields) < 7:
            continue
        domain, name = fields[0], fields[5]
        if not name or not _cookie_host_allowed(domain):
            continue
        kept.append(raw)
    if not kept:
        raise ValueError("Nenhum cookie de youtube.com/google.com encontrado no arquivo.")
    return kept


def save_account_cookies(text):
    if os.environ.get("GUN_COOKIES", "").strip():
        raise ValueError("GUN_COOKIES está definido no ambiente; gerencie o arquivo indicado manualmente.")
    kept = _clean_account_cookie_text(text)
    dest = account_store_path()
    if not dest:
        raise ValueError("Não foi possível determinar a pasta de dados do gUn.")
    try:
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        tmp = dest + ".tmp"
        with open(tmp, "w", encoding="utf-8", newline="\n") as f:
            f.write("# Netscape HTTP Cookie File\n")
            f.write("# Importado pelo gUn (somente youtube.com/google.com)\n")
            f.write("\n".join(kept) + "\n")
        os.replace(tmp, dest)
    except OSError as exc:
        raise ValueError("Não foi possível salvar os cookies: %s" % exc)
    status = account_status()
    if not status.get("connected"):
        try:
            os.remove(dest)
        except OSError:
            pass
        raise ValueError("Os cookies importados não produziram um cabeçalho válido para youtube/google.")
    return status


def disconnect_account():
    if os.environ.get("GUN_COOKIES", "").strip():
        raise ValueError("GUN_COOKIES está definido no ambiente; remova a variável para desconectar pelo app.")
    removed = False
    for path in _account_paths():
        try:
            if os.path.isfile(path):
                os.remove(path)
                removed = True
        except OSError as exc:
            raise ValueError("Não foi possível remover os cookies: %s" % exc)
    return {"ok": True, "removed": removed, "status": account_status()}


ACCOUNT_BROWSERS = ("chrome", "edge", "firefox", "chromium", "brave", "opera", "vivaldi")
ACCOUNT_BROWSER_LABELS = {
    "chrome": "Chrome",
    "edge": "Edge",
    "firefox": "Firefox",
    "chromium": "Chromium",
    "brave": "Brave",
    "opera": "Opera",
    "vivaldi": "Vivaldi",
}
ACCOUNT_BROWSER_AUTO_ORDER = ("chrome", "edge", "firefox", "chromium", "brave", "vivaldi", "opera")


class _QuietYtdlpLogger:
    def debug(self, message):
        pass

    def info(self, message):
        pass

    def warning(self, message):
        pass

    def error(self, message):
        pass


def _browser_cookie_error(browser, exc):
    label = ACCOUNT_BROWSER_LABELS.get(browser, browser)
    msg = str(exc) or exc.__class__.__name__
    low = msg.lower()
    if "could not copy" in low or "being used by another process" in low or isinstance(exc, PermissionError):
        return "feche o %s completamente (inclusive janelas e processos em segundo plano) e tente novamente; se persistir, exporte cookies.txt" % label
    if "dpapi" in low or "decrypt" in low:
        return "o %s protege os cookies com criptografia App-Bound (v20), que não pode ser lida automaticamente; exporte cookies.txt ou use outro navegador" % label
    if isinstance(exc, FileNotFoundError) or "could not find" in low or "not found" in low:
        return "cookies do %s não encontrados; verifique se o navegador está instalado e com sessão aberta no YouTube Music" % label
    return msg


def import_account_from_browser(browser="auto"):
    if os.environ.get("GUN_COOKIES", "").strip():
        raise ValueError("GUN_COOKIES está definido no ambiente; gerencie o arquivo indicado manualmente.")
    import yt_dlp.cookies as yt_cookies  # lazy: só precisa ao importar do navegador

    wanted = (browser or "auto").strip().lower()
    if wanted != "auto" and wanted not in ACCOUNT_BROWSERS:
        raise ValueError("Navegador não suportado: %s." % wanted)
    candidates = ACCOUNT_BROWSER_AUTO_ORDER if wanted == "auto" else (wanted,)
    failures = []
    for candidate in candidates:
        try:
            jar = yt_cookies.extract_cookies_from_browser(
                candidate, None, logger=_QuietYtdlpLogger()
            )
        except Exception as exc:
            failures.append("%s: %s" % (ACCOUNT_BROWSER_LABELS.get(candidate, candidate), _browser_cookie_error(candidate, exc)))
            continue
        tmp = tempfile.NamedTemporaryFile(
            prefix="gun-browser-cookies-", suffix=".txt", delete=False
        )
        tmp_path = tmp.name
        tmp.close()
        try:
            jar.save(tmp_path, ignore_discard=True, ignore_expires=True)
            with open(tmp_path, "r", encoding="utf-8", errors="replace") as f:
                text = f.read()
        finally:
            try:
                os.remove(tmp_path)
            except OSError:
                pass
        try:
            status = save_account_cookies(text)
        except ValueError as exc:
            failures.append(
                "%s: %s" % (ACCOUNT_BROWSER_LABELS.get(candidate, candidate), str(exc))
            )
            continue
        return {"ok": True, "browser": candidate, "status": status}
    if len(failures) == 1:
        raise ValueError(failures[0].split(": ", 1)[1])
    raise ValueError("Não foi possível importar cookies: " + "; ".join(failures))


def test_account_connection():
    try:
        res = resolve("DXB9oMH_n6c", None)
        return {
            "ok": True,
            "source": res.get("source") or "",
            "cookies": bool(res.get("cookies")),
            "status": account_status(),
        }
    except AudioError as exc:
        return {"ok": False, "error": str(exc), "status": account_status()}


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
                "clientVersion": "1.02",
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


def proxy_audio(url, range_header):
    """Fetch an allowed googlevideo URL, capping Range requests to 256 KiB."""
    if not allowed_url(url):
        return 400, "text/plain; charset=utf-8", {}, b"invalid audio url"
    started = time.monotonic_ns()
    headers = {"user-agent": UA_DESKTOP}
    parsed_range = parse_range(range_header)
    if parsed_range is not None:
        start, end = parsed_range
        cap = start + MAX_PROXY_CHUNK - 1
        effective_end = min(end, cap) if end is not None else cap
        headers["range"] = "bytes=%d-%d" % (start, effective_end)
    try:
        resp = requests.get(url, headers=headers, timeout=PROXY_TIMEOUT)
    except requests.RequestException:
        return 502, "text/plain; charset=utf-8", {}, b"upstream_failed"
    dur_us = (time.monotonic_ns() - started) // 1000
    dur_ms = dur_us // 1000
    ct = resp.headers.get("content-type") or "application/octet-stream"
    out_headers = {
        "accept-ranges": "bytes",
        "cache-control": "private, max-age=3600",
        "server-timing": "gun_proxy;dur=%d" % dur_ms,
        "x-gun-proxy-us": str(dur_us),
    }
    cr = resp.headers.get("content-range")
    if cr:
        out_headers["content-range"] = cr
    return resp.status_code, ct, out_headers, resp.content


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
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def _json(self, status, payload, headers=None):
        self._send(status, json.dumps(payload, ensure_ascii=False), "application/json; charset=utf-8", headers)

    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        try:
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
        if length > ACCOUNT_COOKIE_MAX_BYTES + 65536:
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
            if path == "/api/account/cookies":
                data = self._read_json_body()
                cookies = data.get("cookies")
                if not isinstance(cookies, str):
                    raise ValueError("Envie o conteúdo de cookies.txt no campo 'cookies'.")
                status = save_account_cookies(cookies)
                self._json(200, {"ok": True, "status": status}, no_store)
                return
            if path == "/api/account/disconnect":
                self._json(200, disconnect_account(), no_store)
                return
            if path == "/api/account/import-browser":
                data = self._read_json_body()
                browser = data.get("browser") or "auto"
                if not isinstance(browser, str):
                    raise ValueError("Campo 'browser' deve ser uma string.")
                self._json(200, import_account_from_browser(browser), no_store)
                return
            if path == "/api/account/test":
                self._json(200, test_account_connection(), no_store)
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

        if path in ("/api/account", "/api/account/status"):
            self._json(200, account_status(), {"cache-control": "no-store"})
            return

        if path in ("/", "/index.html"):
            index = web_root() / "index.html"
            if not index.is_file():
                self._send(500, "index.html not found", "text/plain; charset=utf-8")
                return
            self._send(200, index.read_bytes(), "text/html; charset=utf-8", {"cache-control": "no-cache"})
            return

        if path in ("/favicon.ico", "/icon.png", "/icon.svg", "/brand-gun.png", "/brand-wm.png"):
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
            try:
                self._json(200, search_library(q, filter_name))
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
            try:
                self._json(200, browse(kind, page_id))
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
            status, ct, headers, body = proxy_audio(url or "", self.headers.get("Range"))
            self._send(status, body, ct, headers)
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


def make_server(host="127.0.0.1", port=0):
    return GunServer((host, port), GunHandler)


def main(argv=None):
    parser = argparse.ArgumentParser(description="gUn backend (dev/web server)")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=8787)
    args = parser.parse_args(argv)
    httpd = make_server(args.host, args.port)
    host, port = httpd.server_address[:2]
    print("gUn backend listening on http://%s:%d" % (host, port), flush=True)
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        httpd.server_close()


if __name__ == "__main__":
    main()
