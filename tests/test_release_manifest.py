"""Tests for tools/build_release_manifest.py."""
from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

import build_release_manifest as manifest_tool  # noqa: E402


def test_build_manifest_hashes_and_classifies_assets(tmp_path):
    assets_dir = tmp_path / "assets"
    assets_dir.mkdir()
    files = {
        "gUnSetup-1.6.0.exe": b"installer",
        "gUn-1.6.0.msi": b"msi",
        "gUn-1.6.0-x86_64.AppImage": b"appimage",
        "gun_1.6.0_amd64.deb": b"deb",
        "latest.json": b"stale manifest",
        "SHA256SUMS.txt": b"stale checksums",
    }
    for name, payload in files.items():
        (assets_dir / name).write_bytes(payload)

    manifest, hashes = manifest_tool.build_manifest(
        assets_dir,
        version="1.6.0",
        tag="v1.6.0",
        repo="vitoryeso/gUn",
        published_at="2026-12-21T00:00:00Z",
    )

    assert manifest["schema"] == 1
    assert manifest["version"] == "1.6.0"
    assert manifest["tag"] == "v1.6.0"
    assert manifest["release_url"] == "https://github.com/vitoryeso/gUn/releases/tag/v1.6.0"
    names = [asset["name"] for asset in manifest["assets"]]
    assert names == sorted(name for name in files if name not in {"latest.json", "SHA256SUMS.txt"})
    by_name = {asset["name"]: asset for asset in manifest["assets"]}
    assert by_name["gUnSetup-1.6.0.exe"]["platform"] == "windows"
    assert by_name["gUnSetup-1.6.0.exe"]["kind"] == "installer"
    assert by_name["gUn-1.6.0.msi"]["kind"] == "msi"
    assert by_name["gUn-1.6.0-x86_64.AppImage"]["platform"] == "linux"
    assert by_name["gUn-1.6.0-x86_64.AppImage"]["kind"] == "appimage"
    assert by_name["gun_1.6.0_amd64.deb"]["kind"] == "deb"
    for name, asset in by_name.items():
        assert asset["size"] == len(files[name])
        assert asset["sha256"] == hashlib.sha256(files[name]).hexdigest()
        assert asset["url"] == f"https://github.com/vitoryeso/gUn/releases/download/v1.6.0/{name}"
        assert hashes[name] == asset["sha256"]

    out_dir = tmp_path / "out"
    manifest_tool.write_manifest(manifest, hashes, out_dir)
    saved = json.loads((out_dir / "latest.json").read_text(encoding="utf-8"))
    assert saved == manifest
    checksum_lines = (out_dir / "SHA256SUMS.txt").read_text(encoding="utf-8").splitlines()
    assert len(checksum_lines) == len(hashes)
    assert all(line.split("  ", 1)[0] == hashes[line.split("  ", 1)[1]] for line in checksum_lines)


def test_build_manifest_rejects_invalid_version_tag_and_empty_dir(tmp_path):
    assets_dir = tmp_path / "assets"
    assets_dir.mkdir()
    (assets_dir / "gUnSetup-1.6.0.exe").write_bytes(b"installer")

    with pytest.raises(ValueError, match="VERSION"):
        manifest_tool.build_manifest(assets_dir, version="1.6", tag="v1.6.0", repo="vitoryeso/gUn")
    with pytest.raises(ValueError, match="tag"):
        manifest_tool.build_manifest(assets_dir, version="1.6.0", tag="v1.5.0", repo="vitoryeso/gUn")
    empty = tmp_path / "empty"
    empty.mkdir()
    with pytest.raises(ValueError, match="nenhum asset"):
        manifest_tool.build_manifest(empty, version="1.6.0", tag="v1.6.0", repo="vitoryeso/gUn")
