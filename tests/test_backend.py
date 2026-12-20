"""Deterministic tests for pure desktop/backend.py helpers (no network)."""
from __future__ import annotations

import base64
import hashlib
import json
import sys
import threading
import time
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

import pytest

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "desktop"))

import backend  # noqa: E402


def _flex(text):
    return {"musicResponsiveListItemFlexColumnRenderer": {"text": {"runs": [{"text": text}]}}}


# ---------------------------------------------------------------------------
# URL / Range sanitisation
# ---------------------------------------------------------------------------

@pytest.mark.parametrize(
    "url,expected",
    [
        ("https://rr1---sn-abc.googlevideo.com/videoplayback?id=1", True),
        ("https://googlevideo.com/videoplayback", True),
        ("http://rr1---sn-abc.googlevideo.com/videoplayback", False),
        ("https://evilgooglevideo.com/x", False),
        ("https://googlevideo.com.evil.com/x", False),
        ("https://music.youtube.com/watch?v=1", False),
        ("", False),
        (None, False),
    ],
)
def test_allowed_url(url, expected):
    assert backend.allowed_url(url) is expected


@pytest.mark.parametrize(
    "header,expected",
    [
        (None, None),
        ("", None),
        ("bytes=0-1023", (0, 1023)),
        ("bytes=100-", (100, None)),
        (" bytes=50-60, 70-80", (50, 60)),
        ("items=0-10", None),
        ("bytes=abc-10", None),
        ("bytes=-500", None),
        ("bytes=10-xyz", (10, None)),
    ],
)
def test_parse_range(header, expected):
    assert backend.parse_range(header) == expected


# ---------------------------------------------------------------------------
# JSON/schema parsing helpers
# ---------------------------------------------------------------------------

def test_flex_and_part_helpers():
    assert backend.split_parts("Artist • Album • 3:45") == ["Artist", "Album", "3:45"]
    assert backend.part_or(["a"], 2) == ""
    assert backend.drop_first(["Artist", "Album", "3:45"]) == "Album • 3:45"
    assert backend.thumb_or_default("", "vid") == "https://i.ytimg.com/vi/vid/mqdefault.jpg"
    assert backend.thumb_or_default("https://x/y.jpg", "vid") == "https://x/y.jpg"


def test_parse_track_variants():
    item = {
        "playlistItemData": {"videoId": "vid1"},
        "flexColumns": [_flex("Numb"), _flex("Música • Linkin Park • Meteora")],
    }
    track = backend.parse_track(item)
    assert track == {
        "id": "vid1",
        "title": "Numb",
        "artist": "Meteora",
        "subtitle": "Música • Linkin Park • Meteora",
    }

    plain = {
        "playlistItemData": {"videoId": "vid2"},
        "flexColumns": [_flex("Song"), _flex("Artist Name")],
    }
    assert backend.parse_track(plain)["artist"] == "Artist Name"

    assert backend.parse_track({"playlistItemData": {"videoId": "x"}}) is None
    assert backend.parse_track({"playlistItemData": {"videoId": "x"}, "flexColumns": [_flex("")]}) is None


def test_parse_results_from_fixture():
    raw = json.dumps(
        {
            "contents": {
                "tabbedSearchResultsRenderer": {
                    "tabs": [
                        {
                            "tabRenderer": {
                                "content": {
                                    "sectionListRenderer": {
                                        "contents": [
                                            {
                                                "musicShelfRenderer": {
                                                    "contents": [
                                                        {
                                                            "musicResponsiveListItemRenderer": {
                                                                "playlistItemData": {"videoId": "abc123"},
                                                                "flexColumns": [
                                                                    _flex("Song A"),
                                                                    _flex("Artist A"),
                                                                ],
                                                            }
                                                        }
                                                    ]
                                                }
                                            }
                                        ]
                                    }
                                }
                            }
                        }
                    ]
                }
            }
        }
    )
    assert backend.parse_results(raw) == [
        {"id": "abc123", "title": "Song A", "artist": "Artist A", "subtitle": "Artist A"}
    ]
    assert backend.parse_results("not json") == []


def test_parse_song_item_and_collection_items():
    song_item = {
        "playlistItemData": {"videoId": "v9"},
        "flexColumns": [_flex("Title"), _flex("Artist • Album • 3:45")],
    }
    assert backend.parse_song_item(song_item) == {
        "kind": "song",
        "id": "v9",
        "title": "Title",
        "subtitle": "Artist",
        "detail": "Album",
        "duration": "3:45",
        "thumb": "https://i.ytimg.com/vi/v9/mqdefault.jpg",
        "subtype": "",
    }
    assert backend.parse_song_item({"flexColumns": [_flex("Title")]}) is None

    artist_item = {
        "flexColumns": [_flex("Queen"), _flex("Artista • 45 mi ouvintes")],
        "navigationEndpoint": {"browseEndpoint": {"browseId": "UC_QUEEN"}},
        "thumbnail": {
            "musicThumbnailRenderer": {
                "thumbnail": {"thumbnails": [{"url": "https://yt3.googleusercontent.com/q.jpg"}]}
            }
        },
    }
    artist = backend.parse_collection_item(artist_item, "artists")
    assert artist["kind"] == "artist"
    assert artist["id"] == "UC_QUEEN"
    assert artist["subtitle"] == "45 mi ouvintes"
    assert artist["subtype"] == "Artista"
    assert artist["thumb"] == "https://yt3.googleusercontent.com/q.jpg"

    album_item = {
        "flexColumns": [_flex("A Night at the Opera"), _flex("Álbum • 1975")],
        "navigationEndpoint": {"browseEndpoint": {"browseId": "MPRE_ALBUM"}},
    }
    album = backend.parse_collection_item(album_item, "albums")
    assert album["kind"] == "album"
    assert album["subtype"] == "Álbum"
    assert album["subtitle"] == "1975"

    playlist_item = {
        "flexColumns": [_flex("Mix"), _flex("Playlist • User")],
        "navigationEndpoint": {"browseEndpoint": {"browseId": "VL_PL"}},
    }
    playlist = backend.parse_collection_item(playlist_item, "playlists")
    assert playlist["kind"] == "playlist"
    assert playlist["subtype"] == "Playlist"
    assert playlist["subtitle"] == "Playlist • User"

    assert backend.parse_collection_item(
        {"flexColumns": [_flex("No id")]}, "artists"
    ) is None


def test_parse_library_raw_fixture():
    raw = json.dumps(
        {
            "contents": {
                "tabbedSearchResultsRenderer": {
                    "tabs": [
                        {
                            "tabRenderer": {
                                "content": {
                                    "sectionListRenderer": {
                                        "contents": [
                                            {
                                                "musicShelfRenderer": {
                                                    "contents": [
                                                        {
                                                            "musicResponsiveListItemRenderer": {
                                                                "playlistItemData": {"videoId": "v1"},
                                                                "flexColumns": [
                                                                    _flex("Track"),
                                                                    _flex("Artist • Album • 4:00"),
                                                                ],
                                                            }
                                                        },
                                                        "garbage",
                                                    ]
                                                }
                                            }
                                        ]
                                    }
                                }
                            }
                        }
                    ]
                }
            }
        }
    )
    out = backend.parse_library_raw(raw, "songs")
    assert len(out) == 1
    assert out[0]["id"] == "v1"
    assert out[0]["duration"] == "4:00"
    assert backend.parse_library_raw("{bad", "songs") == []


def test_iso8601_duration_and_thumbnail_pick():
    assert backend._iso8601_duration_text("PT1H2M3S") == "1:02:03"
    assert backend._iso8601_duration_text("PT45S") == "0:45"
    assert backend._iso8601_duration_text("PT2M") == "2:00"
    assert backend._iso8601_duration_text("invalid") == ""

    snippet = {
        "thumbnails": {
            "default": {"url": "d.jpg"},
            "medium": {"url": "m.jpg"},
            "high": {"url": "h.jpg"},
        }
    }
    assert backend._yt_thumbnail_url(snippet) == "h.jpg"
    assert backend._yt_thumbnail_url({}) == ""


def test_filter_params_known_and_default():
    assert backend.filter_params("artists") == backend.FILTER_PARAMS["artists"]
    assert backend.filter_params("unknown") == backend.DEFAULT_FILTER_PARAMS


# ---------------------------------------------------------------------------
# OAuth helpers
# ---------------------------------------------------------------------------

def _jwt(payload):
    def enc(obj):
        raw = json.dumps(obj).encode("utf-8")
        return base64.urlsafe_b64encode(raw).rstrip(b"=").decode("ascii")

    return enc({"alg": "none"}) + "." + enc(payload) + ".sig"


def test_decode_jwt_payload():
    tok = _jwt({"email": "a@example.com", "sub": "42"})
    assert backend._decode_jwt_payload(tok) == {"email": "a@example.com", "sub": "42"}
    assert backend._decode_jwt_payload("not-a-jwt") == {}
    assert backend._decode_jwt_payload("a.b") == {}
    assert backend._decode_jwt_payload(None) == {}


def test_google_oauth_config_env_file_and_placeholder(monkeypatch, tmp_path):
    monkeypatch.delenv("GUN_GOOGLE_CLIENT_ID", raising=False)
    monkeypatch.delenv("GUN_GOOGLE_CLIENT_SECRET", raising=False)
    monkeypatch.setenv("APPDATA", str(tmp_path / "appdata"))
    monkeypatch.setenv("HOME", str(tmp_path / "home"))

    cfg = backend.google_oauth_config()
    assert cfg["configured"] is False
    assert cfg["source"] == "placeholder"

    client_dir = tmp_path / "appdata" / "gUn"
    client_dir.mkdir(parents=True)
    (client_dir / "google_client.json").write_text(
        json.dumps(
            {
                "installed": {
                    "client_id": "file-client.apps.googleusercontent.com",
                    "client_secret": "file-secret",
                }
            }
        ),
        encoding="utf-8",
    )
    cfg = backend.google_oauth_config()
    assert cfg["configured"] is True
    assert cfg["source"] == "file"
    assert cfg["client_id"] == "file-client.apps.googleusercontent.com"
    assert cfg["client_secret"] == "file-secret"
    assert cfg["config_path"].endswith("google_client.json")

    monkeypatch.setenv("GUN_GOOGLE_CLIENT_ID", "env-client.apps.googleusercontent.com")
    monkeypatch.setenv("GUN_GOOGLE_CLIENT_SECRET", "env-secret")
    cfg = backend.google_oauth_config()
    assert cfg["configured"] is True
    assert cfg["source"] == "env"
    assert cfg["client_id"] == "env-client.apps.googleusercontent.com"


def test_oauth_token_roundtrip_and_logout(monkeypatch, tmp_path):
    monkeypatch.setenv("APPDATA", str(tmp_path))
    monkeypatch.setenv("HOME", str(tmp_path))
    backend.logout_google_account()

    tok = {
        "access_token": "access",
        "refresh_token": "refresh",
        "expires_at": time.time() + 3600,
        "email": "v@example.com",
        "name": "V",
        "scope": "youtube.readonly",
    }
    backend._save_oauth_tokens(tok)
    assert backend._load_oauth_tokens() == tok
    status = backend.account_status()
    assert status["connected"] is True
    assert status["mode"] == "google"
    assert status["email"] == "v@example.com"
    assert "access" not in json.dumps(status)

    result = backend.logout_google_account()
    assert result["removed"] is True
    assert result["status"]["connected"] is False
    assert backend._load_oauth_tokens() == {}


def test_start_google_login_pkce_and_state(monkeypatch, tmp_path):
    monkeypatch.setenv("APPDATA", str(tmp_path))
    monkeypatch.setenv("HOME", str(tmp_path))
    monkeypatch.setenv("GUN_GOOGLE_CLIENT_ID", "client.apps.googleusercontent.com")
    monkeypatch.setenv("GUN_GOOGLE_CLIENT_SECRET", "secret")
    opened = {}
    monkeypatch.setattr(backend.webbrowser, "open", lambda url: opened.setdefault("url", url) or True)
    backend._oauth_last_error = ""
    backend._oauth_pending = None

    result = backend.start_google_login()
    try:
        assert result["ok"] is True
        pending = backend._oauth_pending
        assert pending is not None
        expected_challenge = (
            base64.urlsafe_b64encode(hashlib.sha256(pending["verifier"].encode("ascii")).digest())
            .rstrip(b"=")
            .decode("ascii")
        )
        query = parse_qs(urlsplit(result["auth_url"]).query)
        assert query["response_type"] == ["code"]
        assert query["code_challenge_method"] == ["S256"]
        assert query["code_challenge"] == [expected_challenge]
        assert query["state"] == [pending["state"]]
        assert query["client_id"] == ["client.apps.googleusercontent.com"]
        assert query["redirect_uri"] == [pending["redirect_uri"]]
        assert pending["redirect_uri"].startswith("http://127.0.0.1:")
        assert pending["redirect_uri"].endswith("/oauth/callback")
        assert "youtube.readonly" in query["scope"][0]
        assert opened["url"] == result["auth_url"]
        assert pending["state"] != pending["verifier"]
    finally:
        with backend._oauth_lock:
            if backend._oauth_pending:
                backend._oauth_pending["cancelled"] = True
        deadline = time.time() + 4
        while time.time() < deadline:
            with backend._oauth_lock:
                if backend._oauth_pending is None:
                    break
            time.sleep(0.05)
        assert backend._oauth_pending is None


# ---------------------------------------------------------------------------
# Cookie file parser (env-isolated, no network)
# ---------------------------------------------------------------------------

def test_cookie_header_filters_domains(monkeypatch, tmp_path):
    cookies = tmp_path / "cookies.txt"
    cookies.write_text(
        "\n".join(
            [
                "# Netscape HTTP Cookie File",
                ".youtube.com\tTRUE\t/\tTRUE\t0\tSID\tabc",
                "#HttpOnly_.google.com\tTRUE\t/\tTRUE\t0\tHSID\tdef",
                ".example.com\tTRUE\t/\tTRUE\t0\tOTHER\tzzz",
                "malformed line",
            ]
        ),
        encoding="utf-8",
    )
    monkeypatch.setenv("GUN_COOKIES", str(cookies))
    assert backend.cookies_path() == str(cookies)
    assert backend.cookie_header() == "SID=abc; HSID=def"

    monkeypatch.setenv("GUN_COOKIES", str(tmp_path / "missing.txt"))
    assert backend.cookies_path() == ""
    assert backend.cookie_header() == ""
