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
        "assets": [],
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


class _FakeResponse:
    def __init__(self, status_code, payload):
        self.status_code = status_code
        self._payload = payload

    def json(self):
        return self._payload


def _manifest(version="1.6.0"):
    return {
        "schema": 1,
        "version": version,
        "tag": "v" + version,
        "release_url": f"https://github.com/vitoryeso/gUn/releases/tag/v{version}",
        "assets": [
            {
                "name": f"gUnSetup-{version}.exe",
                "url": f"https://github.com/vitoryeso/gUn/releases/download/v{version}/gUnSetup-{version}.exe",
                "size": 123,
                "sha256": "a" * 64,
                "platform": "windows",
                "kind": "installer",
            }
        ],
    }


def test_normalize_update_manifest_filters_invalid_assets():
    payload = _manifest()
    payload["assets"].extend([
        {"name": "insecure.exe", "url": "http://example.test/bad.exe", "size": 1, "sha256": "b" * 64},
        {"name": "../evil.exe", "url": "https://example.test/evil.exe", "size": 1, "sha256": "c" * 64},
        {"name": "bad-hash.exe", "url": "https://example.test/bad.exe", "size": 1, "sha256": "not-a-sha"},
    ])
    normalized = backend._normalize_update_manifest(payload)
    assert normalized["latest"] == "1.6.0"
    assert normalized["url"] == "https://github.com/vitoryeso/gUn/releases/tag/v1.6.0"
    assert [item["name"] for item in normalized["assets"]] == ["gUnSetup-1.6.0.exe"]


def test_check_for_update_prefers_manifest(monkeypatch, tmp_path):
    monkeypatch.setenv("GUN_VERSION", "1.4.0")
    monkeypatch.delenv("GUN_UPDATE_CHECK", raising=False)
    calls = []

    def fake_get(url, **kwargs):
        calls.append(url)
        if url == backend.UPDATE_MANIFEST_URL:
            return _FakeResponse(200, _manifest("1.6.0"))
        raise AssertionError("GitHub API should not be called when manifest exists")

    monkeypatch.setattr(backend.requests, "get", fake_get)
    backend._update_memory.clear()
    info = backend.check_for_update(cache_path=tmp_path / "update_cache.json", now=1000.0)
    assert info["latest"] == "1.6.0"
    assert info["behind"] is True
    assert info["assets"][0]["sha256"] == "a" * 64
    assert calls == [backend.UPDATE_MANIFEST_URL]


def test_check_for_update_falls_back_to_api_when_manifest_missing(monkeypatch, tmp_path):
    monkeypatch.setenv("GUN_VERSION", "1.4.0")
    monkeypatch.delenv("GUN_UPDATE_CHECK", raising=False)
    calls = []

    def fake_get(url, **kwargs):
        calls.append(url)
        if url == backend.UPDATE_MANIFEST_URL:
            return _FakeResponse(404, {})
        return _FakeResponse(200, {
            "tag_name": "v1.5.0",
            "html_url": "https://github.com/vitoryeso/gUn/releases/tag/v1.5.0",
        })

    monkeypatch.setattr(backend.requests, "get", fake_get)
    backend._update_memory.clear()
    info = backend.check_for_update(cache_path=tmp_path / "update_cache.json", now=1000.0)
    assert info["latest"] == "1.5.0"
    assert info["behind"] is True
    assert info["assets"] == []
    assert calls == [backend.UPDATE_MANIFEST_URL, backend.UPDATE_API_URL]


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
        assert set(data) == {"current", "latest", "url", "behind", "assets"}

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
