"""Tests for version update checking and LAN token auth (no external network)."""
from __future__ import annotations

import http.client
import json
import sys
import threading
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "desktop"))

import backend  # noqa: E402


@pytest.mark.parametrize(
    "value,expected",
    [
        ("1.4.0", (1, 4, 0)),
        ("v1.4.0", (1, 4, 0)),
        ("2.0.10", (2, 0, 10)),
        ("1.4", None),
        ("abc", None),
        ("", None),
        (None, None),
    ],
)
def test_parse_semver(value, expected):
    assert backend.parse_semver(value) == expected


def test_version_is_newer():
    assert backend.version_is_newer("1.5.0", "1.4.0") is True
    assert backend.version_is_newer("v1.4.1", "1.4.0") is True
    assert backend.version_is_newer("1.4.0", "1.4.0") is False
    assert backend.version_is_newer("1.3.9", "1.4.0") is False
    assert backend.version_is_newer("invalid", "1.4.0") is False


def test_current_version_reads_env_or_repo():
    assert backend.current_version() == (ROOT / "VERSION").read_text(encoding="utf-8").strip()


def test_check_for_update_fetches_and_caches(monkeypatch, tmp_path):
    monkeypatch.setenv("GUN_VERSION", "1.4.0")
    monkeypatch.delenv("GUN_UPDATE_CHECK", raising=False)
    cache = tmp_path / "update_cache.json"
    backend._update_memory.clear()
    calls = []

    def fetcher():
        calls.append(1)
        return {"latest": "1.5.0", "url": "https://github.com/vitoryeso/gUn/releases/tag/v1.5.0"}

    now = 2_000_000.0
    info = backend.check_for_update(fetcher=fetcher, cache_path=cache, now=now)
    assert info == {
        "current": "1.4.0",
        "latest": "1.5.0",
        "url": "https://github.com/vitoryeso/gUn/releases/tag/v1.5.0",
        "behind": True,
    }
    assert len(calls) == 1
    assert cache.is_file()

    # Memory cache within 6h: no new fetch.
    info2 = backend.check_for_update(fetcher=fetcher, cache_path=cache, now=now + 3600)
    assert info2["latest"] == "1.5.0" and info2["behind"] is True
    assert len(calls) == 1

    # Disk cache survives memory clear within the TTL.
    backend._update_memory.clear()
    info3 = backend.check_for_update(
        fetcher=lambda: calls.append(2) or {"latest": "9.9.9", "url": "u"},
        cache_path=cache,
        now=now + 6 * 3600 - 1,
    )
    assert info3["latest"] == "1.5.0"
    assert len(calls) == 1

    # Expired cache fetches again.
    info4 = backend.check_for_update(fetcher=fetcher, cache_path=cache, now=now + 6 * 3600 + 1)
    assert info4["latest"] == "1.5.0" and len(calls) == 2

    # Up-to-date latest -> behind False.
    info5 = backend.check_for_update(
        fetcher=lambda: {"latest": "1.4.0", "url": "https://example.test/release"},
        cache_path=cache,
        now=now + 12 * 3600 + 2,
    )
    assert info5["behind"] is False and info5["latest"] == "1.4.0"


def test_check_for_update_disabled_and_failure(monkeypatch, tmp_path):
    monkeypatch.setenv("GUN_VERSION", "1.4.0")
    monkeypatch.setenv("GUN_UPDATE_CHECK", "0")
    cache = tmp_path / "update_cache.json"
    backend._update_memory.clear()
    called = []
    info = backend.check_for_update(
        fetcher=lambda: called.append(1) or {"latest": "9.9.9", "url": "u"},
        cache_path=cache,
        now=1.0,
    )
    assert called == []
    assert info["current"] == "1.4.0" and info["behind"] is False

    monkeypatch.delenv("GUN_UPDATE_CHECK", raising=False)
    backend._update_memory.clear()

    def boom():
        raise backend.requests.RequestException("offline")

    info2 = backend.check_for_update(fetcher=boom, cache_path=tmp_path / "missing.json", now=1.0)
    assert info2["current"] == "1.4.0"
    assert info2["latest"] == "1.4.0"
    assert info2["behind"] is False
    assert info2["url"].startswith("https://github.com/vitoryeso/gUn/releases")


def _start_server(server):
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    return thread


def test_lan_token_protects_routes(monkeypatch):
    monkeypatch.setenv("GUN_UPDATE_CHECK", "0")
    server = backend.make_server("127.0.0.1", 0, lan_token="s3cret-token")
    _start_server(server)
    port = server.server_address[1]
    try:
        conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
        conn.request("GET", "/")
        r = conn.getresponse()
        r.read()
        assert r.status == 401

        conn.request("GET", "/?t=wrong")
        r = conn.getresponse()
        r.read()
        assert r.status == 401

        conn.request("GET", "/api/update")
        r = conn.getresponse()
        r.read()
        assert r.status == 401

        conn.request("GET", "/?t=s3cret-token")
        r = conn.getresponse()
        body = r.read()
        cookie = r.getheader("Set-Cookie") or ""
        assert r.status == 200
        assert b"<!doctype html>" in body
        assert "gun_lan=s3cret-token" in cookie
        assert "HttpOnly" in cookie

        conn.request("GET", "/api/update", headers={"Cookie": "gun_lan=s3cret-token"})
        r = conn.getresponse()
        data = json.loads(r.read().decode("utf-8"))
        assert r.status == 200
        assert set(data) == {"current", "latest", "url", "behind"}

        conn.request("GET", "/api/update?t=s3cret-token")
        r = conn.getresponse()
        r.read()
        assert r.status == 200
        conn.close()
    finally:
        server.shutdown()
        server.server_close()


def test_default_server_has_no_token_auth():
    server = backend.make_server("127.0.0.1", 0)
    _start_server(server)
    port = server.server_address[1]
    try:
        conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
        conn.request("GET", "/")
        r = conn.getresponse()
        r.read()
        assert r.status == 200
        conn.close()
    finally:
        server.shutdown()
        server.server_close()
